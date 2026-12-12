import 'package:thudo/core/swr_resource.dart';
import 'package:thudo/src/rust/api/extra_services.dart' as rust_extra;

export 'package:thudo/src/rust/api/extra_services.dart'
    show
        CampusBusInfoDto,
        CampusBusResponseDto,
        CampusBusRouteDto,
        CareerTalkDto,
        CareerTalksResponseDto,
        CloudServerInfoDto,
        CloudServerInfoResponseDto,
        DiscoverScopeDto,
        DiscoverSearchHitDto,
        DiscoverSearchResponseDto,
        ExtraCacheMetaDto,
        ExtraReadPolicy,
        HallEventDto,
        HallEventsResponseDto,
        LearnIcsEventInputDto,
        LibraryTrafficDto,
        LibraryTrafficResponseDto;

SwrMetadata _toSwrMetadata(rust_extra.ExtraCacheMetaDto meta) {
  final source = switch (meta.source) {
    'memory_cache' => SwrDataSource.memoryCache,
    'persistent_cache' => SwrDataSource.persistentCache,
    _ => SwrDataSource.live,
  };
  return SwrMetadata(
    source: source,
    observedAt: DateTime.tryParse(meta.observedAt),
    isStale: meta.isStale,
  );
}

/// Thin Dart facade over ThuKit Rust extra campus service endpoints.
/// Supports the unified two-step SWR pattern:
/// 1) `ExtraReadPolicy.cacheOnly` for 0ms instant display
/// 2) `ExtraReadPolicy.refresh` for live update without losing cached UI on error
class ThukitExtraServicesRepository {
  const ThukitExtraServicesRepository();

  Future<void> configureCacheDir(String dir) {
    return rust_extra.configureExtraCacheDir(dir: dir);
  }

  Future<void> clearCache() {
    return rust_extra.clearExtraServiceCache();
  }

  Future<SwrPayload<List<rust_extra.HallEventDto>>?> fetchHallEventsWithPolicy({
    int page = 1,
    rust_extra.ExtraReadPolicy policy =
        rust_extra.ExtraReadPolicy.preferFreshCache,
  }) async {
    final res = await rust_extra.fetchHallEventsWithPolicy(
      page: page,
      policy: policy,
    );
    if (res == null) return null;
    return SwrPayload(data: res.items, metadata: _toSwrMetadata(res.meta));
  }

  Future<List<rust_extra.HallEventDto>> fetchHallEvents({int page = 1}) {
    return rust_extra.fetchHallEvents(page: page);
  }

  Future<SwrPayload<List<rust_extra.CareerTalkDto>>?>
      fetchCareerTalksWithPolicy({
    required String dateYyyymmdd,
    rust_extra.ExtraReadPolicy policy =
        rust_extra.ExtraReadPolicy.preferFreshCache,
  }) async {
    final res = await rust_extra.fetchCareerTalksWithPolicy(
      dateYyyymmdd: dateYyyymmdd,
      policy: policy,
    );
    if (res == null) return null;
    return SwrPayload(data: res.items, metadata: _toSwrMetadata(res.meta));
  }

  Future<List<rust_extra.CareerTalkDto>> fetchCareerTalks({
    required String dateYyyymmdd,
  }) {
    return rust_extra.fetchCareerTalks(dateYyyymmdd: dateYyyymmdd);
  }

  Future<SwrPayload<rust_extra.LibraryTrafficDto>?>
      fetchLibraryTrafficWithPolicy({
    rust_extra.ExtraReadPolicy policy =
        rust_extra.ExtraReadPolicy.preferFreshCache,
  }) async {
    final res = await rust_extra.fetchLibraryTrafficWithPolicy(policy: policy);
    if (res == null) return null;
    return SwrPayload(data: res.data, metadata: _toSwrMetadata(res.meta));
  }

  Future<rust_extra.LibraryTrafficDto> fetchLibraryTraffic() {
    return rust_extra.fetchLibraryTraffic();
  }

  Future<List<rust_extra.DiscoverScopeDto>> fetchDiscoverLibScopes() {
    return rust_extra.fetchDiscoverLibScopes();
  }

  Future<SwrPayload<List<rust_extra.DiscoverSearchHitDto>>?>
      searchDiscoverLibWithPolicy({
    required String query,
    String scope = 'default_scope',
    int page = 1,
    int pageSize = 20,
    rust_extra.ExtraReadPolicy policy =
        rust_extra.ExtraReadPolicy.preferFreshCache,
  }) async {
    final res = await rust_extra.searchDiscoverLibWithPolicy(
      query: query,
      scope: scope,
      page: page,
      pageSize: pageSize,
      policy: policy,
    );
    if (res == null) return null;
    return SwrPayload(data: res.items, metadata: _toSwrMetadata(res.meta));
  }

  Future<List<rust_extra.DiscoverSearchHitDto>> searchDiscoverLib({
    required String query,
    String scope = 'default_scope',
    int page = 1,
    int pageSize = 20,
  }) {
    return rust_extra.searchDiscoverLib(
      query: query,
      scope: scope,
      page: page,
      pageSize: pageSize,
    );
  }

  Future<SwrPayload<rust_extra.CloudServerInfoDto>?>
      fetchCloudServerInfoWithPolicy({
    rust_extra.ExtraReadPolicy policy =
        rust_extra.ExtraReadPolicy.preferFreshCache,
  }) async {
    final res = await rust_extra.fetchCloudServerInfoWithPolicy(policy: policy);
    if (res == null) return null;
    return SwrPayload(data: res.data, metadata: _toSwrMetadata(res.meta));
  }

  Future<rust_extra.CloudServerInfoDto> fetchCloudServerInfo() {
    return rust_extra.fetchCloudServerInfo();
  }

  Future<SwrPayload<rust_extra.CampusBusInfoDto>?> fetchCampusBusInfoWithPolicy({
    rust_extra.ExtraReadPolicy policy =
        rust_extra.ExtraReadPolicy.preferFreshCache,
  }) async {
    final res = await rust_extra.fetchCampusBusInfoWithPolicy(policy: policy);
    if (res == null) return null;
    return SwrPayload(data: res.data, metadata: _toSwrMetadata(res.meta));
  }

  Future<rust_extra.CampusBusInfoDto> fetchCampusBusInfo() {
    return rust_extra.fetchCampusBusInfo();
  }

  Future<String> buildLearnIcsCalendar({
    required String calendarName,
    required List<rust_extra.LearnIcsEventInputDto> events,
  }) {
    return rust_extra.buildLearnIcsCalendar(
      calendarName: calendarName,
      events: events,
    );
  }
}
