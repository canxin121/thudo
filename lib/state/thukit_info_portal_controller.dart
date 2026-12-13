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

/// Live [ThuKitInfoPortalGateway] backed by the app-scope [ThuKitClient].
/// Converts SDK errors into [ThuKitFailure] and performs no local caching.
final class ClientInfoPortalGateway implements ThuKitInfoPortalGateway {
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

/// Message mapping for INFO portal failures shown to the user. Only the SDK's
/// structured error or the generic fallback may be rendered.
String infoPortalFailureMessage(Object error) => switch (error) {
  ThuKitFailure failure => thuKitErrorMessage(failure),
  _ => '信息门户读取失败，请稍后重试',
};
