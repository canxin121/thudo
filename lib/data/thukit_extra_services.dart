import 'package:thudo/src/rust/api/extra_services.dart' as rust_extra;

export 'package:thudo/src/rust/api/extra_services.dart'
    show
        CampusBusInfoDto,
        CampusBusRouteDto,
        CareerTalkDto,
        CloudServerInfoDto,
        DiscoverScopeDto,
        DiscoverSearchHitDto,
        HallEventDto,
        LearnIcsEventInputDto,
        LibraryTrafficDto;

/// Thin Dart facade over ThuKit Rust extra campus service endpoints.
/// All network requests, parsing, and throttling stay in Rust.
class ThukitExtraServicesRepository {
  const ThukitExtraServicesRepository();

  Future<List<rust_extra.HallEventDto>> fetchHallEvents({int page = 1}) {
    return rust_extra.fetchHallEvents(page: page);
  }

  Future<List<rust_extra.CareerTalkDto>> fetchCareerTalks({
    required String dateYyyymmdd,
  }) {
    return rust_extra.fetchCareerTalks(dateYyyymmdd: dateYyyymmdd);
  }

  Future<rust_extra.LibraryTrafficDto> fetchLibraryTraffic() {
    return rust_extra.fetchLibraryTraffic();
  }

  Future<List<rust_extra.DiscoverScopeDto>> fetchDiscoverLibScopes() {
    return rust_extra.fetchDiscoverLibScopes();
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

  Future<rust_extra.CloudServerInfoDto> fetchCloudServerInfo() {
    return rust_extra.fetchCloudServerInfo();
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
