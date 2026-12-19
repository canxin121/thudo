import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:thukit/thukit.dart' as sdk;

import '../core/swr_resource.dart';
import '../state/thukit_client_provider.dart';
import 'thukit_failure.dart';

enum ExtraReadPolicy { cacheOnly, preferFreshCache, refresh }

class CampusBusRouteDto {
  const CampusBusRouteDto({
    required this.name,
    required this.departure,
    required this.scheduleSummary,
    required this.stops,
  });

  final String name;
  final String departure;
  final String scheduleSummary;
  final List<String> stops;
}

class CampusBusInfoDto {
  const CampusBusInfoDto({
    required this.weekdayHours,
    required this.weekendHours,
    required this.routes,
    required this.notices,
  });

  final String weekdayHours;
  final String weekendHours;
  final List<CampusBusRouteDto> routes;
  final List<String> notices;
}

class CareerTalkDto {
  const CareerTalkDto({
    required this.title,
    required this.date,
    required this.time,
    required this.location,
    required this.detailUrl,
  });

  final String title;
  final String date;
  final String time;
  final String location;
  final String detailUrl;
}

class CloudServerInfoDto {
  const CloudServerInfoDto({required this.version, required this.features});

  final String version;
  final List<String> features;
}

class DiscoverScopeDto {
  const DiscoverScopeDto({required this.code, required this.name});

  final String code;
  final String name;
}

class DiscoverLoanDto {
  const DiscoverLoanDto({
    required this.loanId,
    required this.title,
    this.dueDate,
    this.dueHour,
    this.renewable = false,
    this.renewed,
    this.loanStatus,
    this.location,
  });

  final String loanId;
  final String title;
  final String? dueDate;
  final String? dueHour;
  final bool renewable;
  final bool? renewed;
  final String? loanStatus;
  final String? location;
}

class DiscoverSearchHitDto {
  const DiscoverSearchHitDto({
    required this.recordId,
    required this.title,
    required this.author,
    required this.publisher,
    required this.year,
    required this.materialType,
  });

  final String recordId;
  final String title;
  final String author;
  final String publisher;
  final String year;
  final String materialType;
}

class HallEventDto {
  const HallEventDto({
    required this.id,
    required this.title,
    required this.category,
    required this.venue,
    required this.showTime,
    required this.priceInfo,
    required this.detailUrl,
  });

  final String id;
  final String title;
  final String category;
  final String venue;
  final String showTime;
  final String priceInfo;
  final String detailUrl;
}

class LibraryTrafficDto {
  const LibraryTrafficDto({
    required this.inLibraryCount,
    required this.usedSeats,
    required this.totalSeats,
    required this.availableSeats,
  });

  final int inLibraryCount;
  final int usedSeats;
  final int totalSeats;
  final int availableSeats;
}

class _CachedExtraEntry<T> {
  const _CachedExtraEntry(this.data, this.observedAt);

  final T data;
  final DateTime observedAt;
}

/// SDK-backed repository for public/extra campus services (Tsinghua Hall,
/// Career Center, Library Traffic, Discover Library, Cloud Server Info, and
/// Campus Bus) with in-memory SWR caching.
class ThukitExtraServicesRepository {
  const ThukitExtraServicesRepository({this.clientLoader});

  final Future<sdk.ThuKitClient> Function()? clientLoader;

  static Future<sdk.ThuKitClient> Function()? _defaultClientLoader;
  static final Map<String, _CachedExtraEntry<Object>> _cache =
      <String, _CachedExtraEntry<Object>>{};
  static const Duration _freshTtl = Duration(minutes: 10);

  static void registerDefaultClientLoader(
    Future<sdk.ThuKitClient> Function() loader,
  ) {
    _defaultClientLoader = loader;
  }

  Future<sdk.ThuKitClient> _client() async {
    final loader = clientLoader ?? _defaultClientLoader;
    if (loader == null) {
      throw StateError('ThuKitClient is not initialized');
    }
    return loader();
  }

  Future<void> configureCacheDir(String dir) async {}

  Future<void> clearCache() async {
    _cache.clear();
  }

  Future<SwrPayload<T>?> _readWithPolicy<T>({
    required String cacheKey,
    required ExtraReadPolicy policy,
    required Future<T> Function(sdk.ThuKitClient client) fetchLive,
  }) async {
    final cached = _cache[cacheKey];
    if (policy == ExtraReadPolicy.cacheOnly) {
      if (cached == null) return null;
      final isStale = DateTime.now().difference(cached.observedAt) > _freshTtl;
      return SwrPayload<T>(
        data: cached.data as T,
        metadata: SwrMetadata(
          source: SwrDataSource.memoryCache,
          observedAt: cached.observedAt,
          isStale: isStale,
        ),
      );
    }
    if (policy == ExtraReadPolicy.preferFreshCache && cached != null) {
      final isStale = DateTime.now().difference(cached.observedAt) > _freshTtl;
      if (!isStale) {
        return SwrPayload<T>(
          data: cached.data as T,
          metadata: SwrMetadata(
            source: SwrDataSource.memoryCache,
            observedAt: cached.observedAt,
            isStale: false,
          ),
        );
      }
    }
    final client = await _client();
    final data = await fetchLive(client);
    final now = DateTime.now();
    _cache[cacheKey] = _CachedExtraEntry<Object>(data as Object, now);
    return SwrPayload<T>(
      data: data,
      metadata: SwrMetadata(
        source: SwrDataSource.live,
        observedAt: now,
        isStale: false,
      ),
    );
  }

  Future<SwrPayload<List<HallEventDto>>?> fetchHallEventsWithPolicy({
    int page = 1,
    ExtraReadPolicy policy = ExtraReadPolicy.preferFreshCache,
  }) => _readWithPolicy<List<HallEventDto>>(
    cacheKey: 'hall:$page',
    policy: policy,
    fetchLive: (client) async {
      final json = await ThuKitFailure.guard(
        () => client.hall.schedule(page: page),
      );
      return _parseHallEvents(json);
    },
  );

  Future<List<HallEventDto>> fetchHallEvents({int page = 1}) async {
    final res = await fetchHallEventsWithPolicy(
      page: page,
      policy: ExtraReadPolicy.refresh,
    );
    return res?.data ?? const <HallEventDto>[];
  }

  Future<SwrPayload<List<CareerTalkDto>>?> fetchCareerTalksWithPolicy({
    required String dateYyyymmdd,
    ExtraReadPolicy policy = ExtraReadPolicy.preferFreshCache,
  }) => _readWithPolicy<List<CareerTalkDto>>(
    cacheKey: 'career:$dateYyyymmdd',
    policy: policy,
    fetchLive: (client) async {
      final isoDate = _formatYyyymmddToIso(dateYyyymmdd);
      final items = await ThuKitFailure.guard(
        () => client.career.dayEvents(isoDate),
      );
      return _parseCareerTalks(items, fallbackDate: isoDate);
    },
  );

  Future<List<CareerTalkDto>> fetchCareerTalks({
    required String dateYyyymmdd,
  }) async {
    final res = await fetchCareerTalksWithPolicy(
      dateYyyymmdd: dateYyyymmdd,
      policy: ExtraReadPolicy.refresh,
    );
    return res?.data ?? const <CareerTalkDto>[];
  }

  Future<SwrPayload<LibraryTrafficDto>?> fetchLibraryTrafficWithPolicy({
    ExtraReadPolicy policy = ExtraReadPolicy.preferFreshCache,
  }) => _readWithPolicy<LibraryTrafficDto>(
    cacheKey: 'library_traffic',
    policy: policy,
    fetchLive: (client) async {
      final json = await ThuKitFailure.guard(
        () => client.libraryTraffic.snapshot(),
      );
      return _parseLibraryTraffic(json);
    },
  );

  Future<LibraryTrafficDto> fetchLibraryTraffic() async {
    final res = await fetchLibraryTrafficWithPolicy(
      policy: ExtraReadPolicy.refresh,
    );
    return res!.data;
  }

  Future<List<DiscoverScopeDto>> fetchDiscoverLibScopes() async {
    final client = await _client();
    final items = await ThuKitFailure.guard(
      () => client.discoverLib.scopes(),
    );
    return items
        .map(
          (m) => DiscoverScopeDto(
            code: _str(m['scope_id'] ?? m['code'] ?? m['id'] ?? m['value']),
            name: _str(m['tab'] ?? m['name'] ?? m['label'] ?? m['title']),
          ),
        )
        .where((s) => s.code.isNotEmpty)
        .toList(growable: false);
  }

  Future<SwrPayload<List<DiscoverLoanDto>>?> fetchDiscoverLibLoansWithPolicy({
    ExtraReadPolicy policy = ExtraReadPolicy.preferFreshCache,
  }) => _readWithPolicy<List<DiscoverLoanDto>>(
    cacheKey: 'discover_loans',
    policy: policy,
    fetchLive: (client) async {
      final map = await ThuKitFailure.guard(
        () => client.discoverLib.loans(),
      );
      final rawLoans = map['loans'] ?? map['items'] ?? const [];
      if (rawLoans is! List<dynamic>) return const <DiscoverLoanDto>[];
      final loans = <DiscoverLoanDto>[];
      for (final m in rawLoans.whereType<Map<String, dynamic>>()) {
        final dueDate = _str(m['due_date'] ?? m['dueDate']);
        final dueHour = _str(m['due_hour'] ?? m['dueHour']);
        final loanStatus = _str(m['loan_status'] ?? m['loanStatus']);
        final location = _str(m['location']);
        loans.add(
          DiscoverLoanDto(
            loanId: _str(m['loan_id'] ?? m['loanId'] ?? m['id']),
            title: _str(m['title']),
            dueDate: dueDate.isEmpty ? null : dueDate,
            dueHour: dueHour.isEmpty ? null : dueHour,
            renewable: m['renewable'] == true,
            renewed: m['renewed'] is bool ? m['renewed'] as bool : null,
            loanStatus: loanStatus.isEmpty ? null : loanStatus,
            location: location.isEmpty ? null : location,
          ),
        );
      }
      return loans;
    },
  );

  Future<List<DiscoverLoanDto>> fetchDiscoverLibLoans() async {
    final res = await fetchDiscoverLibLoansWithPolicy(
      policy: ExtraReadPolicy.refresh,
    );
    return res?.data ?? const <DiscoverLoanDto>[];
  }

  Future<SwrPayload<List<DiscoverSearchHitDto>>?> searchDiscoverLibWithPolicy({
    required String query,
    String scope = 'default_scope',
    int page = 1,
    int pageSize = 20,
    ExtraReadPolicy policy = ExtraReadPolicy.preferFreshCache,
  }) => _readWithPolicy<List<DiscoverSearchHitDto>>(
    cacheKey: 'discover:$scope:$page:$pageSize:${query.trim()}',
    policy: policy,
    fetchLive: (client) async {
      final offset = (page - 1).clamp(0, 10000) * pageSize;
      final json = await ThuKitFailure.guard(
        () => client.discoverLib.search(
          keyword: query,
          scope: scope,
          offset: offset,
          pageSize: pageSize,
        ),
      );
      return _parseDiscoverHits(json);
    },
  );

  Future<List<DiscoverSearchHitDto>> searchDiscoverLib({
    required String query,
    String scope = 'default_scope',
    int page = 1,
    int pageSize = 20,
  }) async {
    final res = await searchDiscoverLibWithPolicy(
      query: query,
      scope: scope,
      page: page,
      pageSize: pageSize,
      policy: ExtraReadPolicy.refresh,
    );
    return res?.data ?? const <DiscoverSearchHitDto>[];
  }

  Future<SwrPayload<CloudServerInfoDto>?> fetchCloudServerInfoWithPolicy({
    ExtraReadPolicy policy = ExtraReadPolicy.preferFreshCache,
  }) => _readWithPolicy<CloudServerInfoDto>(
    cacheKey: 'cloud_server_info',
    policy: policy,
    fetchLive: (client) async {
      final json = await ThuKitFailure.guard(
        () => client.cloud.serverInfo(),
      );
      final rawFeatures = json['features'];
      final features = rawFeatures is List
          ? rawFeatures.map((e) => e.toString()).toList(growable: false)
          : const <String>[];
      return CloudServerInfoDto(
        version: _str(json['version']),
        features: features,
      );
    },
  );

  Future<CloudServerInfoDto> fetchCloudServerInfo() async {
    final res = await fetchCloudServerInfoWithPolicy(
      policy: ExtraReadPolicy.refresh,
    );
    return res!.data;
  }

  Future<SwrPayload<CampusBusInfoDto>?> fetchCampusBusInfoWithPolicy({
    ExtraReadPolicy policy = ExtraReadPolicy.preferFreshCache,
  }) => _readWithPolicy<CampusBusInfoDto>(
    cacheKey: 'campus_bus',
    policy: policy,
    fetchLive: (client) async {
      final json = await ThuKitFailure.guard(
        () => client.campusBus.liveOrFallback(),
      );
      return _parseCampusBus(json);
    },
  );

  Future<CampusBusInfoDto> fetchCampusBusInfo() async {
    final res = await fetchCampusBusInfoWithPolicy(
      policy: ExtraReadPolicy.refresh,
    );
    return res!.data;
  }
}

final extraServicesRepositoryProvider = Provider<ThukitExtraServicesRepository>(
  (ref) => ThukitExtraServicesRepository(
    clientLoader: () => ref.read(thuKitClientProvider.future),
  ),
);

String _str(Object? value) => value?.toString().trim() ?? '';

int _int(Object? value) {
  if (value is int) return value;
  if (value is num) return value.toInt();
  return int.tryParse(value?.toString().trim() ?? '') ?? 0;
}

String _formatYyyymmddToIso(String raw) {
  final cleaned = raw.trim();
  if (cleaned.length == 8 && !cleaned.contains('-')) {
    return '${cleaned.substring(0, 4)}-${cleaned.substring(4, 6)}-${cleaned.substring(6, 8)}';
  }
  return cleaned;
}

List<HallEventDto> _parseHallEvents(Map<String, dynamic> json) {
  final rawList =
      json['items'] ?? json['events'] ?? json['list'] ?? json['records'];
  if (rawList is! List) return const <HallEventDto>[];
  return rawList
      .whereType<Map>()
      .map((item) {
        final m = Map<String, dynamic>.from(item);
        return HallEventDto(
          id: _str(m['id'] ?? m['eventId'] ?? m['event_id']),
          title: _str(m['title'] ?? m['name']),
          category: _str(m['category'] ?? m['type'] ?? m['channel']),
          venue: _str(m['venue'] ?? m['place'] ?? m['location']),
          showTime: _str(
            m['showTime'] ?? m['show_time'] ?? m['time'] ?? m['date'],
          ),
          priceInfo: _str(
            m['ticket_price'] ?? m['priceInfo'] ?? m['price_info'] ?? m['price'],
          ),
          detailUrl: _str(m['detailUrl'] ?? m['detail_url'] ?? m['url']),
        );
      })
      .where((e) => e.title.isNotEmpty)
      .toList(growable: false);
}

List<CareerTalkDto> _parseCareerTalks(
  List<Map<String, dynamic>> items, {
  required String fallbackDate,
}) {
  return items
      .map((m) {
        final timeSlot = _str(m['time_slot'] ?? m['timeSlot'] ?? m['time']);
        final startTime = _str(m['start_time'] ?? m['startTime']);
        final endTime = _str(m['end_time'] ?? m['endTime']);
        final resolvedTime = timeSlot.isNotEmpty
            ? timeSlot
            : (startTime.isNotEmpty && endTime.isNotEmpty
                ? '$startTime-$endTime'
                : (startTime.isNotEmpty ? startTime : endTime));
        return CareerTalkDto(
          title: _str(m['title'] ?? m['name'] ?? m['company']),
          date: _str(m['date']).isNotEmpty ? _str(m['date']) : fallbackDate,
          time: resolvedTime,
          location: _str(m['location'] ?? m['place'] ?? m['venue']),
          detailUrl: _str(m['detailUrl'] ?? m['detail_url'] ?? m['url']),
        );
      })
      .where((e) => e.title.isNotEmpty)
      .toList(growable: false);
}

LibraryTrafficDto _parseLibraryTraffic(Map<String, dynamic> json) {
  final inLib = _int(
    json['inLibraryCount'] ??
        json['in_library_count'] ??
        json['insideCount'] ??
        json['inside_count'],
  );
  final used = _int(json['usedSeats'] ?? json['used_seats'] ?? json['used']);
  final total = _int(
    json['totalSeats'] ?? json['total_seats'] ?? json['total'],
  );
  final available = _int(
    json['availableSeats'] ??
        json['available_seats'] ??
        json['available'] ??
        (total > used ? total - used : 0),
  );
  return LibraryTrafficDto(
    inLibraryCount: inLib,
    usedSeats: used,
    totalSeats: total,
    availableSeats: available,
  );
}

List<DiscoverSearchHitDto> _parseDiscoverHits(Map<String, dynamic> json) {
  final rawList = json['items'] ?? json['hits'] ?? json['docs'] ?? json['list'];
  if (rawList is! List) return const <DiscoverSearchHitDto>[];
  return rawList
      .whereType<Map>()
      .map((item) {
        final m = Map<String, dynamic>.from(item);
        final rawCreators = m['creators'];
        final creatorsStr = rawCreators is List
            ? rawCreators.map(_str).where((s) => s.isNotEmpty).join(', ')
            : _str(rawCreators);
        final author = creatorsStr.isNotEmpty
            ? creatorsStr
            : _str(m['author'] ?? m['creator']);
        return DiscoverSearchHitDto(
          recordId: _str(m['recordId'] ?? m['record_id'] ?? m['id']),
          title: _str(m['title']),
          author: author,
          publisher: _str(m['publisher']),
          year: _str(m['creation_date'] ?? m['year'] ?? m['date']),
          materialType: _str(
            m['resource_type'] ??
                m['materialType'] ??
                m['material_type'] ??
                m['type'],
          ),
        );
      })
      .where((h) => h.title.isNotEmpty)
      .toList(growable: false);
}

CampusBusInfoDto _parseCampusBus(Map<String, dynamic> map) {
  final rawRoutes = map['routes'];
  final routes = <CampusBusRouteDto>[];
  if (rawRoutes is List) {
    for (final item in rawRoutes) {
      if (item is! Map) continue;
      final r = Map<String, dynamic>.from(item);
      final rawStops = r['stops'];
      final stops = rawStops is List
          ? rawStops
              .map((s) => s is Map ? _str(s['name'] ?? s['title']) : _str(s))
              .where((s) => s.isNotEmpty)
              .toList(growable: false)
          : const <String>[];
      routes.add(
        CampusBusRouteDto(
          name: _str(r['name'] ?? r['title']),
          departure: _str(r['departure_hub'] ?? r['departure'] ?? r['origin']),
          scheduleSummary: _str(
            r['operating_hours'] ??
                r['scheduleSummary'] ??
                r['schedule_summary'] ??
                r['schedule'],
          ),
          stops: stops,
        ),
      );
    }
  }
  final rawNotices = map['notices'];
  final notices = rawNotices is List
      ? rawNotices
          .map(
            (n) => n is Map
                ? _str(n['body'] ?? n['content'] ?? n['title'])
                : _str(n),
          )
          .where((n) => n.isNotEmpty)
          .toList(growable: false)
      : const <String>[];
  final rawOperatingHours = map['operating_hours'];
  final opMap = rawOperatingHours is Map ? rawOperatingHours : null;
  return CampusBusInfoDto(
    weekdayHours: _str(
      opMap?['weekday'] ?? map['weekdayHours'] ?? map['weekday_hours'],
    ),
    weekendHours: _str(
      opMap?['weekend_holiday'] ??
          opMap?['weekend'] ??
          map['weekendHours'] ??
          map['weekend_hours'],
    ),
    routes: routes,
    notices: notices,
  );
}
