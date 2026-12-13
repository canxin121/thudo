import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:thukit/info_portal.dart';

import '../data/thukit_failure.dart';
import 'thukit_client_provider.dart';

/// Gateway wrapping ThuKit's INFO portal endpoints: workbench snapshot,
/// portal messages, campus events, portal apps catalog, department guide &
/// phonebook, graduate progress overview, and self-print applications.
abstract class ThuKitInfoPortalGateway {
  Future<InfoWorkbenchSummary> workbenchSummary();

  Future<InfoPortalMessagePage> portalMessages({
    required bool read,
    int page = 1,
  });

  Future<InfoPortalMessageDetail> portalMessageDetail(String msgId);

  Future<void> markPortalMessageRead(String msgId);

  Future<InfoWorkbenchApps> workbenchApps();

  Future<List<InfoLoginLogEntry>> loginLogs();

  Future<InfoEventPage> events({
    String? category,
    String? department,
    int page = 1,
  });

  Future<InfoEventPage> searchEvents(
    String keyword, {
    String scope = 'future',
    int page = 1,
  });

  Future<InfoEventDetail> eventDetail(String eventId);

  Future<InfoEventPage> favoriteEvents({bool past = false, int page = 1});

  Future<void> setEventFavorite(String eventId, {required bool favorited});

  Future<String> exportEventIcs(InfoEventItem event);

  Future<List<PortalAppCategoryGroup>> portalAppsAll();

  Future<void> setPortalAppFavorite(String yyfwId, {required bool favorited});

  Future<List<DepartmentGuideUnit>> departmentGuideUnits();

  Future<List<DepartmentPhoneEntry>> departmentPhonebook(String unitCode);

  Future<GraduateProgressOverview> graduateProgressOverview();

  Future<List<SelfPrintApplication>> selfPrintApplications(String kind);
}

/// Extended INFO portal gateway exposing the additional `thukit` workbench,
/// campus events, portal apps, unified search, department guide, news,
/// graduate transcript, profile, and SSO redirect endpoints.
abstract class ThuKitInfoPortalExtendedGateway
    implements ThuKitInfoPortalGateway {
  Future<List<InfoWorkbenchTodoGroup>> workbenchTodosMore();

  Future<InfoWorkbenchDonePage> workbenchTodosDone({int page = 1});

  Future<List<InfoFavoriteDepartment>> workbenchFavoriteDepartments();

  Future<void> clearWorkbenchTodoCache();

  Future<void> updateWorkbenchFavoriteSort(List<String> scids);

  Future<List<InfoEventMonthDay>> eventsMonthCalendar({
    required int year,
    required int month,
  });

  Future<List<InfoEventItem>> eventsDay(String date);

  Future<InfoEventPage> subscribedEvents({bool past = false, int page = 1});

  Future<List<InfoEventSubscriptionRule>> eventSubscriptionRules();

  Future<InfoEventWriteResult> addEventSubscription({
    String? categoryCode,
    String? departmentCode,
    String? keyword,
  });

  Future<void> deleteEventSubscription(String ruleId);

  Future<void> setEventLike(String eventId, {required bool liked});

  Future<List<PortalAppEntry>> portalApps({
    String? categoryCode,
    String? departmentCode,
    String? keyword,
    int page = 1,
    int pageSize = 20,
  });

  Future<List<PortalAppEntry>> portalSuggestedApps();

  Future<List<String>> portalSelfFavoriteAppIds();

  Future<void> setPortalAppLike(String yyfwId, {required bool liked});

  Future<PortalUnifiedSearchCounts> unifiedSearchCounts(String keyword);

  Future<PortalUnifiedSearchPage> unifiedSearch({
    required String keyword,
    int page = 1,
    int pageSize = 10,
  });

  Future<List<DepartmentServiceItem>> departmentServiceItems(String unitCode);

  Future<List<DepartmentServiceItem>> searchDepartmentServiceItems(
    String keyword,
  );

  Future<List<InfoHomeNewsItem>> homeNews(String channelId);

  Future<bool> newsIsLike(String xxid);

  Future<InfoDownloadedFile> downloadNewsAttachment(String fileId);

  Future<Uint8List> downloadSelfPrintTranscriptPdf(String sqid);

  Future<GraduateEnglishTranscript> graduateEnglishTranscript();

  Future<InfoUserProfile> userProfile();

  Future<String> resolveAppRedirectUrl(String yyfwIdOrRoamingUrl);
}

/// Further extended INFO portal gateway exposing 师生综合服务大厅 (`serviceHall*`),
/// portal app description, search history, and filter tree endpoints.
abstract class ThuKitInfoPortalServiceHallGateway
    implements ThuKitInfoPortalExtendedGateway {
  Future<InfoServiceHallCount> serviceHallCount();

  Future<InfoServiceHallPage> serviceHallList({
    int currentPage = 1,
    int perPageNum = 10,
    String? keyword,
    String? roleCode,
    String? businessTypeCode,
    String? handlingModeCode,
    String? departmentCode,
    String? orderBy,
  });

  Future<InfoServiceHallInitCodes> serviceHallInitCodes();

  Future<List<InfoServiceHallItem>> serviceHallCommonList();

  Future<List<InfoServiceHallItem>> serviceHallFavoritesList();

  Future<InfoPortalAppDescription> portalAppDescription(String yyfwId);

  Future<InfoPortalSearchHistory> portalSearchHistory();

  Future<InfoPortalFilterTree> portalFilterTree();

  Future<String> serviceHallDetailUrl(String sxid);
}

/// Optional INFO portal gateway exposing campus event category/department
/// filter dictionaries (`eventFilters`).
abstract class ThuKitInfoPortalEventFiltersGateway
    implements ThuKitInfoPortalGateway {
  Future<InfoEventFilters> eventFilters();
}

/// Backward-compatible dispatch for extended INFO portal endpoints on any
/// [ThuKitInfoPortalGateway] instance (including legacy test fakes).
extension ThuKitInfoPortalGatewayExtensions on ThuKitInfoPortalGateway {
  Future<List<InfoWorkbenchTodoGroup>> workbenchTodosMore() {
    final self = this;
    if (self is ThuKitInfoPortalExtendedGateway) {
      return self.workbenchTodosMore();
    }
    return Future<List<InfoWorkbenchTodoGroup>>.value(
      const <InfoWorkbenchTodoGroup>[],
    );
  }

  Future<InfoWorkbenchDonePage> workbenchTodosDone({int page = 1}) {
    final self = this;
    if (self is ThuKitInfoPortalExtendedGateway) {
      return self.workbenchTodosDone(page: page);
    }
    return Future<InfoWorkbenchDonePage>.value(
      InfoWorkbenchDonePage(
        page: page,
        totalPages: 0,
        totalRows: 0,
        items: const <InfoWorkbenchDoneTodo>[],
      ),
    );
  }

  Future<List<InfoFavoriteDepartment>> workbenchFavoriteDepartments() {
    final self = this;
    if (self is ThuKitInfoPortalExtendedGateway) {
      return self.workbenchFavoriteDepartments();
    }
    return Future<List<InfoFavoriteDepartment>>.value(
      const <InfoFavoriteDepartment>[],
    );
  }

  Future<void> clearWorkbenchTodoCache() {
    final self = this;
    if (self is ThuKitInfoPortalExtendedGateway) {
      return self.clearWorkbenchTodoCache();
    }
    return Future<void>.value();
  }

  Future<void> updateWorkbenchFavoriteSort(List<String> scids) {
    final self = this;
    if (self is ThuKitInfoPortalExtendedGateway) {
      return self.updateWorkbenchFavoriteSort(scids);
    }
    return Future<void>.value();
  }

  Future<List<InfoEventMonthDay>> eventsMonthCalendar({
    required int year,
    required int month,
  }) {
    final self = this;
    if (self is ThuKitInfoPortalExtendedGateway) {
      return self.eventsMonthCalendar(year: year, month: month);
    }
    return Future<List<InfoEventMonthDay>>.value(const <InfoEventMonthDay>[]);
  }

  Future<List<InfoEventItem>> eventsDay(String date) {
    final self = this;
    if (self is ThuKitInfoPortalExtendedGateway) {
      return self.eventsDay(date);
    }
    return Future<List<InfoEventItem>>.value(const <InfoEventItem>[]);
  }

  Future<InfoEventPage> subscribedEvents({bool past = false, int page = 1}) {
    final self = this;
    if (self is ThuKitInfoPortalExtendedGateway) {
      return self.subscribedEvents(past: past, page: page);
    }
    return Future<InfoEventPage>.value(
      InfoEventPage(
        page: page,
        totalPages: 0,
        totalRows: 0,
        hasMore: false,
        groups: const <InfoEventDateGroup>[],
      ),
    );
  }

  Future<List<InfoEventSubscriptionRule>> eventSubscriptionRules() {
    final self = this;
    if (self is ThuKitInfoPortalExtendedGateway) {
      return self.eventSubscriptionRules();
    }
    return Future<List<InfoEventSubscriptionRule>>.value(
      const <InfoEventSubscriptionRule>[],
    );
  }

  Future<InfoEventWriteResult> addEventSubscription({
    String? categoryCode,
    String? departmentCode,
    String? keyword,
  }) {
    final self = this;
    if (self is ThuKitInfoPortalExtendedGateway) {
      return self.addEventSubscription(
        categoryCode: categoryCode,
        departmentCode: departmentCode,
        keyword: keyword,
      );
    }
    return Future<InfoEventWriteResult>.value(
      const InfoEventWriteResult(accepted: false),
    );
  }

  Future<void> deleteEventSubscription(String ruleId) {
    final self = this;
    if (self is ThuKitInfoPortalExtendedGateway) {
      return self.deleteEventSubscription(ruleId);
    }
    return Future<void>.value();
  }

  Future<void> setEventLike(String eventId, {required bool liked}) {
    final self = this;
    if (self is ThuKitInfoPortalExtendedGateway) {
      return self.setEventLike(eventId, liked: liked);
    }
    return Future<void>.value();
  }

  Future<List<PortalAppEntry>> portalApps({
    String? categoryCode,
    String? departmentCode,
    String? keyword,
    int page = 1,
    int pageSize = 20,
  }) {
    final self = this;
    if (self is ThuKitInfoPortalExtendedGateway) {
      return self.portalApps(
        categoryCode: categoryCode,
        departmentCode: departmentCode,
        keyword: keyword,
        page: page,
        pageSize: pageSize,
      );
    }
    return Future<List<PortalAppEntry>>.value(const <PortalAppEntry>[]);
  }

  Future<List<PortalAppEntry>> portalSuggestedApps() {
    final self = this;
    if (self is ThuKitInfoPortalExtendedGateway) {
      return self.portalSuggestedApps();
    }
    return Future<List<PortalAppEntry>>.value(const <PortalAppEntry>[]);
  }

  Future<List<String>> portalSelfFavoriteAppIds() {
    final self = this;
    if (self is ThuKitInfoPortalExtendedGateway) {
      return self.portalSelfFavoriteAppIds();
    }
    return Future<List<String>>.value(const <String>[]);
  }

  Future<void> setPortalAppLike(String yyfwId, {required bool liked}) {
    final self = this;
    if (self is ThuKitInfoPortalExtendedGateway) {
      return self.setPortalAppLike(yyfwId, liked: liked);
    }
    return Future<void>.value();
  }

  Future<PortalUnifiedSearchCounts> unifiedSearchCounts(String keyword) {
    final self = this;
    if (self is ThuKitInfoPortalExtendedGateway) {
      return self.unifiedSearchCounts(keyword);
    }
    return Future<PortalUnifiedSearchCounts>.value(
      const PortalUnifiedSearchCounts(
        allTotal: 0,
        newsTotal: 0,
        eventsTotal: 0,
        appsTotal: 0,
        personalTotal: 0,
      ),
    );
  }

  Future<PortalUnifiedSearchPage> unifiedSearch({
    required String keyword,
    int page = 1,
    int pageSize = 10,
  }) {
    final self = this;
    if (self is ThuKitInfoPortalExtendedGateway) {
      return self.unifiedSearch(
        keyword: keyword,
        page: page,
        pageSize: pageSize,
      );
    }
    return Future<PortalUnifiedSearchPage>.value(
      PortalUnifiedSearchPage(
        page: page,
        pageSize: pageSize,
        totalRows: 0,
        totalPages: 0,
        hasMore: false,
        items: const <PortalUnifiedSearchItem>[],
      ),
    );
  }

  Future<List<DepartmentServiceItem>> departmentServiceItems(String unitCode) {
    final self = this;
    if (self is ThuKitInfoPortalExtendedGateway) {
      return self.departmentServiceItems(unitCode);
    }
    return Future<List<DepartmentServiceItem>>.value(
      const <DepartmentServiceItem>[],
    );
  }

  Future<List<DepartmentServiceItem>> searchDepartmentServiceItems(
    String keyword,
  ) {
    final self = this;
    if (self is ThuKitInfoPortalExtendedGateway) {
      return self.searchDepartmentServiceItems(keyword);
    }
    return Future<List<DepartmentServiceItem>>.value(
      const <DepartmentServiceItem>[],
    );
  }

  Future<List<InfoHomeNewsItem>> homeNews(String channelId) {
    final self = this;
    if (self is ThuKitInfoPortalExtendedGateway) {
      return self.homeNews(channelId);
    }
    return Future<List<InfoHomeNewsItem>>.value(const <InfoHomeNewsItem>[]);
  }

  Future<bool> newsIsLike(String xxid) {
    final self = this;
    if (self is ThuKitInfoPortalExtendedGateway) {
      return self.newsIsLike(xxid);
    }
    return Future<bool>.value(false);
  }

  Future<InfoDownloadedFile> downloadNewsAttachment(String fileId) {
    final self = this;
    if (self is ThuKitInfoPortalExtendedGateway) {
      return self.downloadNewsAttachment(fileId);
    }
    return Future<InfoDownloadedFile>.value(
      InfoDownloadedFile(bytes: Uint8List(0)),
    );
  }

  Future<Uint8List> downloadSelfPrintTranscriptPdf(String sqid) {
    final self = this;
    if (self is ThuKitInfoPortalExtendedGateway) {
      return self.downloadSelfPrintTranscriptPdf(sqid);
    }
    return Future<Uint8List>.value(Uint8List(0));
  }

  Future<GraduateEnglishTranscript> graduateEnglishTranscript() {
    final self = this;
    if (self is ThuKitInfoPortalExtendedGateway) {
      return self.graduateEnglishTranscript();
    }
    return Future<GraduateEnglishTranscript>.value(
      const GraduateEnglishTranscript(
        stage: '',
        courses: <GraduateEnglishCourseGrade>[],
      ),
    );
  }

  Future<InfoUserProfile> userProfile() {
    final self = this;
    if (self is ThuKitInfoPortalExtendedGateway) {
      return self.userProfile();
    }
    return Future<InfoUserProfile>.value(
      const InfoUserProfile(userId: '', rawFields: <String, String>{}),
    );
  }

  Future<String> resolveAppRedirectUrl(String yyfwIdOrRoamingUrl) {
    final self = this;
    if (self is ThuKitInfoPortalExtendedGateway) {
      return self.resolveAppRedirectUrl(yyfwIdOrRoamingUrl);
    }
    final trimmed = yyfwIdOrRoamingUrl.trim();
    if (trimmed.startsWith('http://') || trimmed.startsWith('https://')) {
      return Future<String>.value(trimmed);
    }
    return Future<String>.value(
      'https://info.tsinghua.edu.cn/f/info/portal_fg/common/roamingToApp'
      '?yyfwid=${Uri.encodeQueryComponent(trimmed)}',
    );
  }

  Future<InfoServiceHallCount> serviceHallCount() {
    final self = this;
    if (self is ThuKitInfoPortalServiceHallGateway) {
      return self.serviceHallCount();
    }
    return Future<InfoServiceHallCount>.value(
      const InfoServiceHallCount(
        onlineCount: 0,
        totalItems: 0,
        totalViews: 0,
      ),
    );
  }

  Future<InfoServiceHallPage> serviceHallList({
    int currentPage = 1,
    int perPageNum = 10,
    String? keyword,
    String? roleCode,
    String? businessTypeCode,
    String? handlingModeCode,
    String? departmentCode,
    String? orderBy,
  }) {
    final self = this;
    if (self is ThuKitInfoPortalServiceHallGateway) {
      return self.serviceHallList(
        currentPage: currentPage,
        perPageNum: perPageNum,
        keyword: keyword,
        roleCode: roleCode,
        businessTypeCode: businessTypeCode,
        handlingModeCode: handlingModeCode,
        departmentCode: departmentCode,
        orderBy: orderBy,
      );
    }
    return Future<InfoServiceHallPage>.value(
      InfoServiceHallPage(
        currentPage: currentPage,
        perPage: perPageNum,
        totalRows: 0,
        totalPages: 0,
        items: const <InfoServiceHallItem>[],
      ),
    );
  }

  Future<InfoServiceHallInitCodes> serviceHallInitCodes() {
    final self = this;
    if (self is ThuKitInfoPortalServiceHallGateway) {
      return self.serviceHallInitCodes();
    }
    return Future<InfoServiceHallInitCodes>.value(
      const InfoServiceHallInitCodes(
        roles: <InfoServiceHallCodeOption>[],
        businessTypes: <InfoServiceHallCodeOption>[],
        handlingModes: <InfoServiceHallCodeOption>[],
        departments: <InfoServiceHallCodeOption>[],
      ),
    );
  }

  Future<List<InfoServiceHallItem>> serviceHallCommonList() {
    final self = this;
    if (self is ThuKitInfoPortalServiceHallGateway) {
      return self.serviceHallCommonList();
    }
    return Future<List<InfoServiceHallItem>>.value(
      const <InfoServiceHallItem>[],
    );
  }

  Future<List<InfoServiceHallItem>> serviceHallFavoritesList() {
    final self = this;
    if (self is ThuKitInfoPortalServiceHallGateway) {
      return self.serviceHallFavoritesList();
    }
    return Future<List<InfoServiceHallItem>>.value(
      const <InfoServiceHallItem>[],
    );
  }

  Future<InfoPortalAppDescription> portalAppDescription(String yyfwId) {
    final self = this;
    if (self is ThuKitInfoPortalServiceHallGateway) {
      return self.portalAppDescription(yyfwId);
    }
    return Future<InfoPortalAppDescription>.value(
      InfoPortalAppDescription(appId: yyfwId, description: ''),
    );
  }

  Future<InfoPortalSearchHistory> portalSearchHistory() {
    final self = this;
    if (self is ThuKitInfoPortalServiceHallGateway) {
      return self.portalSearchHistory();
    }
    return Future<InfoPortalSearchHistory>.value(
      const InfoPortalSearchHistory(
        recentQueries: <String>[],
        popularQueries: <String>[],
        entries: <InfoPortalSearchHistoryEntry>[],
      ),
    );
  }

  Future<InfoPortalFilterTree> portalFilterTree() {
    final self = this;
    if (self is ThuKitInfoPortalServiceHallGateway) {
      return self.portalFilterTree();
    }
    return Future<InfoPortalFilterTree>.value(
      const InfoPortalFilterTree(
        categories: <InfoPortalFilterTreeNode>[],
        departments: <InfoPortalFilterTreeNode>[],
      ),
    );
  }

  Future<String> serviceHallDetailUrl(String sxid) {
    final self = this;
    if (self is ThuKitInfoPortalServiceHallGateway) {
      return self.serviceHallDetailUrl(sxid);
    }
    final trimmed = sxid.trim();
    return Future<String>.value(
      'https://info.tsinghua.edu.cn/f/service/detail/'
      '${Uri.encodeComponent(trimmed)}',
    );
  }

  Future<InfoEventFilters> eventFilters() {
    final self = this;
    if (self is ThuKitInfoPortalEventFiltersGateway) {
      return self.eventFilters();
    }
    return Future<InfoEventFilters>.value(
      InfoEventFilters(
        categories: const <InfoEventCategoryOption>[],
        departments: const <InfoEventDepartmentOption>[],
      ),
    );
  }
}

/// Live [ThuKitInfoPortalGateway] backed by the app-scope [ThuKitClient].
/// Converts SDK errors into [ThuKitFailure] and performs no local caching.
final class ClientInfoPortalGateway
    implements
        ThuKitInfoPortalServiceHallGateway,
        ThuKitInfoPortalEventFiltersGateway {
  const ClientInfoPortalGateway(this._client);

  final ThuKitClient _client;

  @override
  Future<InfoWorkbenchSummary> workbenchSummary() =>
      ThuKitFailure.guard(() => _client.infoPortal.workbenchSummary());

  @override
  Future<InfoPortalMessagePage> portalMessages({
    required bool read,
    int page = 1,
  }) => ThuKitFailure.guard(
    () => _client.infoPortal.portalMessages(readOnly: read, page: page),
  );

  @override
  Future<InfoPortalMessageDetail> portalMessageDetail(String msgId) =>
      ThuKitFailure.guard(() => _client.infoPortal.portalMessageDetail(msgId));

  @override
  Future<void> markPortalMessageRead(String msgId) => ThuKitFailure.guard(
    () => _client.infoPortal.markPortalMessageRead(msgId),
  );

  @override
  Future<InfoWorkbenchApps> workbenchApps() =>
      ThuKitFailure.guard(() => _client.infoPortal.workbenchApps());

  @override
  Future<List<InfoLoginLogEntry>> loginLogs() =>
      ThuKitFailure.guard(() => _client.infoPortal.loginLogs());

  @override
  Future<InfoEventPage> events({
    String? category,
    String? department,
    int page = 1,
  }) => ThuKitFailure.guard(
    () => _client.infoPortal.events(
      category: category,
      department: department,
      page: page,
    ),
  );

  @override
  Future<InfoEventPage> searchEvents(
    String keyword, {
    String scope = 'future',
    int page = 1,
  }) => ThuKitFailure.guard(
    () => _client.infoPortal.searchEvents(
      keyword: keyword,
      scope: scope,
      page: page,
    ),
  );

  @override
  Future<InfoEventDetail> eventDetail(String eventId) =>
      ThuKitFailure.guard(() => _client.infoPortal.eventDetail(eventId));

  @override
  Future<InfoEventPage> favoriteEvents({bool past = false, int page = 1}) =>
      ThuKitFailure.guard(
        () => _client.infoPortal.favoriteEvents(past: past, page: page),
      );

  @override
  Future<void> setEventFavorite(String eventId, {required bool favorited}) =>
      ThuKitFailure.guard(
        () => _client.infoPortal.setEventFavorite(eventId, favorited: favorited),
      );

  @override
  Future<String> exportEventIcs(InfoEventItem event) =>
      ThuKitFailure.guard(() => _client.infoPortal.exportEventIcs(event));

  @override
  Future<List<PortalAppCategoryGroup>> portalAppsAll() =>
      ThuKitFailure.guard(() => _client.infoPortal.portalAppsAll());

  @override
  Future<void> setPortalAppFavorite(String yyfwId, {required bool favorited}) =>
      ThuKitFailure.guard(
        () => _client.infoPortal.setPortalAppFavorite(
          yyfwId,
          favorited: favorited,
        ),
      );

  @override
  Future<List<DepartmentGuideUnit>> departmentGuideUnits() =>
      ThuKitFailure.guard(() => _client.infoPortal.departmentGuideUnits());

  @override
  Future<List<DepartmentPhoneEntry>> departmentPhonebook(String unitCode) =>
      ThuKitFailure.guard(
        () => _client.infoPortal.departmentPhonebook(unitCode),
      );

  @override
  Future<GraduateProgressOverview> graduateProgressOverview() =>
      ThuKitFailure.guard(() => _client.infoPortal.graduateProgressOverview());

  @override
  Future<List<SelfPrintApplication>> selfPrintApplications(String kind) =>
      ThuKitFailure.guard(() => _client.infoPortal.selfPrintApplications(kind));

  @override
  Future<List<InfoWorkbenchTodoGroup>> workbenchTodosMore() =>
      ThuKitFailure.guard(() => _client.infoPortal.workbenchTodosMore());

  @override
  Future<InfoWorkbenchDonePage> workbenchTodosDone({int page = 1}) =>
      ThuKitFailure.guard(
        () => _client.infoPortal.workbenchTodosDone(page: page),
      );

  @override
  Future<List<InfoFavoriteDepartment>> workbenchFavoriteDepartments() =>
      ThuKitFailure.guard(
        () => _client.infoPortal.workbenchFavoriteDepartments(),
      );

  @override
  Future<void> clearWorkbenchTodoCache() =>
      ThuKitFailure.guard(() => _client.infoPortal.clearWorkbenchTodoCache());

  @override
  Future<void> updateWorkbenchFavoriteSort(List<String> scids) =>
      ThuKitFailure.guard(
        () => _client.infoPortal.updateWorkbenchFavoriteSort(scids),
      );

  @override
  Future<List<InfoEventMonthDay>> eventsMonthCalendar({
    required int year,
    required int month,
  }) => ThuKitFailure.guard(
    () => _client.infoPortal.eventsMonthCalendar(year: year, month: month),
  );

  @override
  Future<List<InfoEventItem>> eventsDay(String date) =>
      ThuKitFailure.guard(() => _client.infoPortal.eventsDay(date));

  @override
  Future<InfoEventPage> subscribedEvents({bool past = false, int page = 1}) =>
      ThuKitFailure.guard(
        () => _client.infoPortal.subscribedEvents(past: past, page: page),
      );

  @override
  Future<InfoEventFilters> eventFilters() =>
      ThuKitFailure.guard(() => _client.infoPortal.eventFilters());

  @override
  Future<List<InfoEventSubscriptionRule>> eventSubscriptionRules() =>
      ThuKitFailure.guard(() => _client.infoPortal.eventSubscriptionRules());

  @override
  Future<InfoEventWriteResult> addEventSubscription({
    String? categoryCode,
    String? departmentCode,
    String? keyword,
  }) => ThuKitFailure.guard(
    () => _client.infoPortal.addEventSubscription(
      categoryCode: categoryCode,
      departmentCode: departmentCode,
      keyword: keyword,
    ),
  );

  @override
  Future<void> deleteEventSubscription(String ruleId) => ThuKitFailure.guard(
    () => _client.infoPortal.deleteEventSubscription(ruleId),
  );

  @override
  Future<void> setEventLike(String eventId, {required bool liked}) =>
      ThuKitFailure.guard(
        () => _client.infoPortal.setEventLike(eventId, liked: liked),
      );

  @override
  Future<List<PortalAppEntry>> portalApps({
    String? categoryCode,
    String? departmentCode,
    String? keyword,
    int page = 1,
    int pageSize = 20,
  }) => ThuKitFailure.guard(
    () => _client.infoPortal.portalApps(
      categoryCode: categoryCode,
      departmentCode: departmentCode,
      keyword: keyword,
      page: page,
      pageSize: pageSize,
    ),
  );

  @override
  Future<List<PortalAppEntry>> portalSuggestedApps() =>
      ThuKitFailure.guard(() => _client.infoPortal.portalSuggestedApps());

  @override
  Future<List<String>> portalSelfFavoriteAppIds() =>
      ThuKitFailure.guard(() => _client.infoPortal.portalSelfFavoriteAppIds());

  @override
  Future<void> setPortalAppLike(String yyfwId, {required bool liked}) =>
      ThuKitFailure.guard(
        () => _client.infoPortal.setPortalAppLike(yyfwId, liked: liked),
      );

  @override
  Future<PortalUnifiedSearchCounts> unifiedSearchCounts(String keyword) =>
      ThuKitFailure.guard(
        () => _client.infoPortal.unifiedSearchCounts(keyword),
      );

  @override
  Future<PortalUnifiedSearchPage> unifiedSearch({
    required String keyword,
    int page = 1,
    int pageSize = 10,
  }) => ThuKitFailure.guard(
    () => _client.infoPortal.unifiedSearch(
      keyword: keyword,
      page: page,
      pageSize: pageSize,
    ),
  );

  @override
  Future<List<DepartmentServiceItem>> departmentServiceItems(String unitCode) =>
      ThuKitFailure.guard(
        () => _client.infoPortal.departmentServiceItems(unitCode),
      );

  @override
  Future<List<DepartmentServiceItem>> searchDepartmentServiceItems(
    String keyword,
  ) => ThuKitFailure.guard(
    () => _client.infoPortal.searchDepartmentServiceItems(keyword),
  );

  @override
  Future<List<InfoHomeNewsItem>> homeNews(String channelId) =>
      ThuKitFailure.guard(() => _client.infoPortal.homeNews(channelId));

  @override
  Future<bool> newsIsLike(String xxid) =>
      ThuKitFailure.guard(() => _client.infoPortal.newsIsLike(xxid));

  @override
  Future<InfoDownloadedFile> downloadNewsAttachment(String fileId) =>
      ThuKitFailure.guard(
        () => _client.infoPortal.downloadNewsAttachment(fileId),
      );

  @override
  Future<Uint8List> downloadSelfPrintTranscriptPdf(String sqid) =>
      ThuKitFailure.guard(
        () => _client.infoPortal.downloadSelfPrintTranscriptPdf(sqid),
      );

  @override
  Future<GraduateEnglishTranscript> graduateEnglishTranscript() =>
      ThuKitFailure.guard(
        () => _client.infoPortal.graduateEnglishTranscript(),
      );

  @override
  Future<InfoUserProfile> userProfile() =>
      ThuKitFailure.guard(() => _client.infoPortal.userProfile());

  @override
  Future<String> resolveAppRedirectUrl(String yyfwIdOrRoamingUrl) =>
      ThuKitFailure.guard(
        () => _client.infoPortal.resolveAppRedirectUrl(yyfwIdOrRoamingUrl),
      );

  @override
  Future<InfoServiceHallCount> serviceHallCount() =>
      ThuKitFailure.guard(() => _client.infoPortal.serviceHallCount());

  @override
  Future<InfoServiceHallPage> serviceHallList({
    int currentPage = 1,
    int perPageNum = 10,
    String? keyword,
    String? roleCode,
    String? businessTypeCode,
    String? handlingModeCode,
    String? departmentCode,
    String? orderBy,
  }) => ThuKitFailure.guard(
    () => _client.infoPortal.serviceHallList(
      currentPage: currentPage,
      perPageNum: perPageNum,
      keyword: keyword,
      roleCode: roleCode,
      businessTypeCode: businessTypeCode,
      handlingModeCode: handlingModeCode,
      departmentCode: departmentCode,
      orderBy: orderBy,
    ),
  );

  @override
  Future<InfoServiceHallInitCodes> serviceHallInitCodes() =>
      ThuKitFailure.guard(() => _client.infoPortal.serviceHallInitCodes());

  @override
  Future<List<InfoServiceHallItem>> serviceHallCommonList() =>
      ThuKitFailure.guard(() => _client.infoPortal.serviceHallCommonList());

  @override
  Future<List<InfoServiceHallItem>> serviceHallFavoritesList() =>
      ThuKitFailure.guard(() => _client.infoPortal.serviceHallFavoritesList());

  @override
  Future<InfoPortalAppDescription> portalAppDescription(String yyfwId) =>
      ThuKitFailure.guard(
        () => _client.infoPortal.portalAppDescription(yyfwId),
      );

  @override
  Future<InfoPortalSearchHistory> portalSearchHistory() =>
      ThuKitFailure.guard(() => _client.infoPortal.portalSearchHistory());

  @override
  Future<InfoPortalFilterTree> portalFilterTree() =>
      ThuKitFailure.guard(() => _client.infoPortal.portalFilterTree());

  @override
  Future<String> serviceHallDetailUrl(String sxid) =>
      ThuKitFailure.guard(() => _client.infoPortal.serviceHallDetailUrl(sxid));
}

/// App-scope INFO portal gateway resolved from [thuKitClientProvider].
/// Offline tests override this provider with a deterministic fake.
final thuKitInfoPortalProvider = FutureProvider<ThuKitInfoPortalGateway>((
  ref,
) async {
  final client = await ref.watch(thuKitClientProvider.future);
  return ClientInfoPortalGateway(client);
});

/// Aggregated INFO workbench snapshot.
final infoWorkbenchSummaryProvider =
    FutureProvider.autoDispose<InfoWorkbenchSummary>((ref) async {
      final gateway = await ref.watch(thuKitInfoPortalProvider.future);
      return gateway.workbenchSummary();
    }, retry: (_, _) => null);

/// Frequent and favorite workbench applications.
final infoWorkbenchAppsProvider =
    FutureProvider.autoDispose<InfoWorkbenchApps>((ref) async {
      final gateway = await ref.watch(thuKitInfoPortalProvider.future);
      return gateway.workbenchApps();
    }, retry: (_, _) => null);

/// INFO portal login audit log entries.
final infoLoginLogsProvider =
    FutureProvider.autoDispose<List<InfoLoginLogEntry>>((ref) async {
      final gateway = await ref.watch(thuKitInfoPortalProvider.future);
      return gateway.loginLogs();
    }, retry: (_, _) => null);

/// First page of INFO portal messages keyed by read status (`false` = unread,
/// `true` = read).
final infoPortalMessagesProvider =
    FutureProvider.autoDispose.family<InfoPortalMessagePage, bool>((
      ref,
      read,
    ) async {
      final gateway = await ref.watch(thuKitInfoPortalProvider.future);
      return gateway.portalMessages(read: read);
    }, retry: (_, _) => null);

/// All grouped student portal applications.
final infoPortalAppsCatalogProvider =
    FutureProvider.autoDispose<List<PortalAppCategoryGroup>>((ref) async {
      final gateway = await ref.watch(thuKitInfoPortalProvider.future);
      return gateway.portalAppsAll();
    }, retry: (_, _) => null);

/// Department service guide units (`xjgfwcx`).
final infoDepartmentGuideUnitsProvider =
    FutureProvider.autoDispose<List<DepartmentGuideUnit>>((ref) async {
      final gateway = await ref.watch(thuKitInfoPortalProvider.future);
      return gateway.departmentGuideUnits();
    }, retry: (_, _) => null);

/// Department phonebook entries keyed by unit code (`dwh`).
final infoDepartmentPhonebookProvider =
    FutureProvider.autoDispose.family<List<DepartmentPhoneEntry>, String>((
      ref,
      unitCode,
    ) async {
      final gateway = await ref.watch(thuKitInfoPortalProvider.future);
      return gateway.departmentPhonebook(unitCode);
    }, retry: (_, _) => null);

/// Read-only graduate academic progress overview from `zhjw`.
final infoGraduateProgressProvider =
    FutureProvider.autoDispose<GraduateProgressOverview>((ref) async {
      final gateway = await ref.watch(thuKitInfoPortalProvider.future);
      return gateway.graduateProgressOverview();
    }, retry: (_, _) => null);

/// Graduate self-print applications keyed by kind (`'transcript'` or
/// `'enrollment'`).
final infoSelfPrintApplicationsProvider =
    FutureProvider.autoDispose.family<List<SelfPrintApplication>, String>((
      ref,
      kind,
    ) async {
      final gateway = await ref.watch(thuKitInfoPortalProvider.future);
      return gateway.selfPrintApplications(kind);
    }, retry: (_, _) => null);

/// Paginated completed INFO workbench todos keyed by page number (1-based).
final infoWorkbenchTodosDoneProvider =
    FutureProvider.autoDispose.family<InfoWorkbenchDonePage, int>((
      ref,
      page,
    ) async {
      final gateway = await ref.watch(thuKitInfoPortalProvider.future);
      return gateway.workbenchTodosDone(page: page);
    }, retry: (_, _) => null);

/// Additional pending INFO workbench todo groups.
final infoWorkbenchTodosMoreProvider =
    FutureProvider.autoDispose<List<InfoWorkbenchTodoGroup>>((ref) async {
      final gateway = await ref.watch(thuKitInfoPortalProvider.future);
      return gateway.workbenchTodosMore();
    }, retry: (_, _) => null);

/// Favorited INFO workbench departments.
final infoWorkbenchFavoriteDepartmentsProvider =
    FutureProvider.autoDispose<List<InfoFavoriteDepartment>>((ref) async {
      final gateway = await ref.watch(thuKitInfoPortalProvider.future);
      return gateway.workbenchFavoriteDepartments();
    }, retry: (_, _) => null);

/// Department service guide items keyed by unit code (`dwh`).
final infoDepartmentServiceItemsProvider =
    FutureProvider.autoDispose.family<List<DepartmentServiceItem>, String>((
      ref,
      unitCode,
    ) async {
      final gateway = await ref.watch(thuKitInfoPortalProvider.future);
      return gateway.departmentServiceItems(unitCode);
    }, retry: (_, _) => null);

/// INFO portal user profile (`grjbxx`).
final infoUserProfileProvider = FutureProvider.autoDispose<InfoUserProfile>((
  ref,
) async {
  final gateway = await ref.watch(thuKitInfoPortalProvider.future);
  return gateway.userProfile();
}, retry: (_, _) => null);

/// Graduate English transcript (`zhjw`).
final infoGraduateEnglishTranscriptProvider =
    FutureProvider.autoDispose<GraduateEnglishTranscript>((ref) async {
      final gateway = await ref.watch(thuKitInfoPortalProvider.future);
      return gateway.graduateEnglishTranscript();
    }, retry: (_, _) => null);

/// 师生综合服务大厅 aggregate counts (`queryServiceCount`).
final infoServiceHallCountProvider =
    FutureProvider.autoDispose<InfoServiceHallCount>((ref) async {
      final gateway = await ref.watch(thuKitInfoPortalProvider.future);
      return gateway.serviceHallCount();
    }, retry: (_, _) => null);

/// 师生综合服务大厅 filter code dictionaries (`queryServiceInitCode`).
final infoServiceHallInitCodesProvider =
    FutureProvider.autoDispose<InfoServiceHallInitCodes>((ref) async {
      final gateway = await ref.watch(thuKitInfoPortalProvider.future);
      return gateway.serviceHallInitCodes();
    }, retry: (_, _) => null);

/// Common 师生综合服务大厅 items (`queryCommonServiceList`).
final infoServiceHallCommonListProvider =
    FutureProvider.autoDispose<List<InfoServiceHallItem>>((ref) async {
      final gateway = await ref.watch(thuKitInfoPortalProvider.future);
      return gateway.serviceHallCommonList();
    }, retry: (_, _) => null);

/// Favorited 师生综合服务大厅 items (`queryFavoritesServiceList`).
final infoServiceHallFavoritesListProvider =
    FutureProvider.autoDispose<List<InfoServiceHallItem>>((ref) async {
      final gateway = await ref.watch(thuKitInfoPortalProvider.future);
      return gateway.serviceHallFavoritesList();
    }, retry: (_, _) => null);

/// Campus event category & department filter options (`hdrc_fg`).
final infoEventFiltersProvider = FutureProvider.autoDispose<InfoEventFilters>((
  ref,
) async {
  final gateway = await ref.watch(thuKitInfoPortalProvider.future);
  return gateway.eventFilters();
}, retry: (_, _) => null);

/// Campus event subscription rules (`hdrc_fg`).
final infoEventSubscriptionRulesProvider =
    FutureProvider.autoDispose<List<InfoEventSubscriptionRule>>((ref) async {
      final gateway = await ref.watch(thuKitInfoPortalProvider.future);
      return gateway.eventSubscriptionRules();
    }, retry: (_, _) => null);

/// INFO portal recent & popular search history.
final infoPortalSearchHistoryProvider =
    FutureProvider.autoDispose<InfoPortalSearchHistory>((ref) async {
      final gateway = await ref.watch(thuKitInfoPortalProvider.future);
      return gateway.portalSearchHistory();
    }, retry: (_, _) => null);

/// INFO portal category & department filter tree.
final infoPortalFilterTreeProvider =
    FutureProvider.autoDispose<InfoPortalFilterTree>((ref) async {
      final gateway = await ref.watch(thuKitInfoPortalProvider.future);
      return gateway.portalFilterTree();
    }, retry: (_, _) => null);

/// Message mapping for INFO portal failures shown to the user. Only the SDK's
/// structured error or the generic fallback may be rendered.
String infoPortalFailureMessage(Object error) => switch (error) {
  ThuKitFailure failure => thuKitErrorMessage(failure),
  _ => '信息门户读取失败，请稍后重试',
};
