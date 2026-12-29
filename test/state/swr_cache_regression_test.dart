import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:thudo/core/core.dart';
import 'package:thudo/data/laundry_read.dart';
import 'package:thudo/data/residence_preferences.dart';
import 'package:thudo/data/thukit_electricity_read.dart';
import 'package:thudo/data/thukit_failure.dart';
import 'package:thudo/data/thukit_news_read.dart';
import 'package:thudo/data/thukit_registrar_read.dart';
import 'package:thudo/data/thukit_service_hall_read.dart';
import 'package:thudo/features/overview/widgets/service_glance_preview.dart';
import 'package:thudo/features/services/widgets/service_card.dart';
import 'package:thudo/state/residence_preferences_controller.dart';
import 'package:thudo/state/swr_async_value.dart';
import 'package:thudo/state/thukit_electricity_controller.dart';
import 'package:thudo/state/thukit_laundry_controller.dart';
import 'package:thudo/state/thukit_news_controller.dart';
import 'package:thudo/state/thukit_registrar_controller.dart';
import 'package:thudo/state/thukit_thos_controller.dart';
import 'package:thukit/electricity.dart' as elec_sdk;
import 'package:thukit/laundry.dart' as laundry_sdk;
import 'package:thukit/news.dart' as news_sdk;
import 'package:thukit/read.dart' as provenance;
import 'package:thukit/registrar_calendar.dart' as reg_sdk;
import 'package:thukit/service_hall.dart' as hall_sdk;

provenance.ReadMetadata _staleMeta(DateTime observedAt) =>
    provenance.ReadMetadata(
      source: provenance.ReadSource.clientCache,
      freshness: provenance.CacheFreshness.stale,
      observedAt: observedAt,
      coverage: provenance.ReadCoverage.complete,
    );

provenance.ReadMetadata _liveMeta(DateTime observedAt) =>
    provenance.ReadMetadata(
      source: provenance.ReadSource.live,
      freshness: provenance.CacheFreshness.notApplicable,
      observedAt: observedAt,
      coverage: provenance.ReadCoverage.complete,
    );

class _StaleThenRefreshElectricityRead implements ThuKitElectricityRead {
  final policies = <provenance.ReadPolicy>[];
  bool failRefresh = false;
  bool cacheMissOnCacheOnly = false;
  Completer<provenance.ReadResult<elec_sdk.ElectricityRemainder>>?
      pendingRefresh;

  @override
  Future<provenance.ReadResult<elec_sdk.ElectricityRemainder>> remainder({
    provenance.ReadPolicy policy = provenance.ReadPolicy.preferFreshCache,
  }) async {
    policies.add(policy);
    if (policy == provenance.ReadPolicy.cacheOnly) {
      if (cacheMissOnCacheOnly) {
        throw const ThuKitFailure(service: 'electricity', code: 'cache_miss');
      }
      return provenance.ReadResult(
        data: const elec_sdk.ElectricityRemainder(
          value: 31.4,
          updateTime: '2026-12-28 09:00',
        ),
        metadata: _staleMeta(DateTime.utc(2026, 12, 28, 1, 0)),
      );
    }
    if (failRefresh) {
      throw const ThuKitFailure(
        service: 'electricity',
        code: 'network_unavailable',
      );
    }
    if (policy == provenance.ReadPolicy.refresh && pendingRefresh != null) {
      return pendingRefresh!.future;
    }
    return provenance.ReadResult(
      data: const elec_sdk.ElectricityRemainder(
        value: 99.8,
        updateTime: '2026-12-30 09:00',
      ),
      metadata: _liveMeta(DateTime.utc(2026, 12, 30, 1, 0)),
    );
  }

  @override
  Future<provenance.ReadResult<elec_sdk.ElectricityPaymentHistory>>
  paymentHistory({
    provenance.ReadPolicy policy = provenance.ReadPolicy.preferFreshCache,
  }) async {
    return provenance.ReadResult(
      data: elec_sdk.ElectricityPaymentHistory(
        records: const <elec_sdk.ElectricityPaymentRecord>[],
        isEmpty: true,
      ),
      metadata: _liveMeta(DateTime.utc(2026, 12, 30, 1, 0)),
    );
  }
}

class _SwrFailingNewsRead implements ThuKitNewsRead {
  bool failNext = false;

  @override
  Future<provenance.ReadResult<news_sdk.NewsPage>> articles({
    required int page,
    int pageSize = 20,
    news_sdk.NewsSourceReference? source,
    news_sdk.NewsChannelReference? channel,
    required provenance.ReadPolicy policy,
  }) async {
    if (failNext) {
      throw const ThuKitFailure(service: 'news', code: 'network_unavailable');
    }
    return provenance.ReadResult(
      data: news_sdk.NewsPage(
        page: page,
        articles: const <news_sdk.NewsArticle>[],
      ),
      metadata: _liveMeta(DateTime.utc(2026, 12, 30, 1, 0)),
    );
  }

  @override
  Future<provenance.ReadResult<news_sdk.NewsCatalog>> catalog() =>
      throw UnimplementedError();

  @override
  Future<provenance.ReadResult<news_sdk.NewsPage>> search({
    required int page,
    required String keyword,
    news_sdk.NewsChannelReference? channel,
    bool exactMatch = false,
    required provenance.ReadPolicy policy,
  }) => throw UnimplementedError();

  @override
  Future<provenance.ReadResult<news_sdk.NewsArticleDetail>> article({
    required news_sdk.NewsArticleReference reference,
    required provenance.ReadPolicy policy,
  }) => throw UnimplementedError();

  @override
  Future<provenance.ReadResult<news_sdk.NewsFavorites>> favorites() =>
      throw UnimplementedError();

  @override
  Future<provenance.ReadResult<news_sdk.NewsSubscriptions>> subscriptions() =>
      throw UnimplementedError();

  @override
  Future<provenance.ReadResult<news_sdk.NewsPage>> subscriptionArticles({
    required news_sdk.NewsSubscriptionReference reference,
    required int page,
  }) => throw UnimplementedError();
}

class _SwrFailingRegistrarRead implements ThuKitRegistrarRead {
  bool failNext = false;

  @override
  Future<provenance.ReadResult<reg_sdk.GradeReport>> grades({
    reg_sdk.GradeSource? source,
    provenance.ReadPolicy policy = provenance.ReadPolicy.preferFreshCache,
  }) async {
    if (failNext) {
      throw const ThuKitFailure(
        service: 'registrar',
        code: 'network_unavailable',
      );
    }
    return provenance.ReadResult(
      data: reg_sdk.GradeReport(
        stage: reg_sdk.AcademicStage.graduate,
        kind: null,
        courses: const <reg_sdk.CourseGrade>[],
      ),
      metadata: _liveMeta(DateTime.utc(2026, 12, 30, 1, 0)),
    );
  }

  @override
  Future<provenance.ReadResult<reg_sdk.ExamReport>> exams({
    provenance.ReadPolicy policy = provenance.ReadPolicy.preferFreshCache,
  }) => throw UnimplementedError();

  @override
  Future<provenance.ReadResult<reg_sdk.SemesterSchedule>> semesterSchedule({
    provenance.ReadPolicy policy = provenance.ReadPolicy.preferFreshCache,
  }) => throw UnimplementedError();

  @override
  Future<provenance.ReadResult<reg_sdk.LearnTermCalendar>> learnTerms() =>
      throw UnimplementedError();

  @override
  Future<provenance.ReadResult<reg_sdk.SchoolCalendarImage>>
  schoolCalendarImage({
    int? year,
    required reg_sdk.SchoolCalendarSemester semester,
    required reg_sdk.SchoolCalendarLanguage language,
  }) => throw UnimplementedError();
}

class _SwrFailingServiceHallRead implements ThuKitServiceHallRead {
  bool failNext = false;

  @override
  Future<provenance.ReadResult<hall_sdk.ServiceHallPending>> pending({
    required hall_sdk.ServiceHallReadPolicy policy,
  }) async {
    if (failNext) {
      throw const ThuKitFailure(
        service: 'service_hall',
        code: 'network_unavailable',
      );
    }
    return provenance.ReadResult(
      data: hall_sdk.ServiceHallPending(
        tasks: const <hall_sdk.ServiceHallTask>[],
        reportedPendingCount: 0,
        coverage: provenance.ReadCoverage.complete,
      ),
      metadata: _liveMeta(DateTime.utc(2026, 12, 30, 1, 0)),
    );
  }

  @override
  Future<provenance.ReadResult<hall_sdk.ServiceHallDirectory>> services({
    required hall_sdk.ServiceHallReadPolicy policy,
  }) async {
    if (failNext) {
      throw const ThuKitFailure(
        service: 'service_hall',
        code: 'network_unavailable',
      );
    }
    return provenance.ReadResult(
      data: hall_sdk.ServiceHallDirectory(
        services: const <hall_sdk.ServiceHallService>[],
        reportedTotal: 0,
        coverage: provenance.ReadCoverage.complete,
      ),
      metadata: _liveMeta(DateTime.utc(2026, 12, 30, 1, 0)),
    );
  }

  @override
  Future<provenance.ReadResult<hall_sdk.ServiceHallTaskList>> tasks({
    required hall_sdk.ServiceHallTaskView view,
    required hall_sdk.ServiceHallReadPolicy policy,
  }) => throw UnimplementedError();

  @override
  Future<provenance.ReadResult<hall_sdk.ServiceHallPhaseDetails>> phaseDetails({
    required hall_sdk.ServiceHallPhaseReference reference,
    required hall_sdk.ServiceHallReadPolicy policy,
  }) => throw UnimplementedError();
}

class _SpyLaundryGateway implements PolicyAwareLaundryReadGateway {
  final roomPolicies = <laundry_sdk.ReadPolicy>[];

  @override
  Future<List<laundry_sdk.LaundryProviderOption>> providers() async =>
      const <laundry_sdk.LaundryProviderOption>[];

  @override
  Future<List<laundry_sdk.LaundryBuildingGroup>> buildings(
    String provider,
  ) async => const <laundry_sdk.LaundryBuildingGroup>[];

  @override
  Future<List<laundry_sdk.LaundryBuildingGroup>> buildingsWithPolicy(
    String provider, {
    required laundry_sdk.ReadPolicy policy,
  }) async => const <laundry_sdk.LaundryBuildingGroup>[];

  @override
  Future<laundry_sdk.LaundryRoomsReport> rooms({
    required String provider,
    required String buildingId,
  }) => roomsWithPolicy(
    provider: provider,
    buildingId: buildingId,
    policy: laundry_sdk.ReadPolicy.preferFreshCache,
  );

  @override
  Future<laundry_sdk.LaundryRoomsReport> roomsWithPolicy({
    required String provider,
    required String buildingId,
    required laundry_sdk.ReadPolicy policy,
  }) async {
    roomPolicies.add(policy);
    if (policy == laundry_sdk.ReadPolicy.cacheOnly) {
      throw const ThuKitFailure(service: 'laundry', code: 'cache_miss');
    }
    return laundry_sdk.LaundryRoomsReport(
      provider: provider,
      fetchedAt: DateTime.utc(2026, 12, 30, 1, 0),
      rooms: const <laundry_sdk.LaundryRoom>[],
      failedCategories: const <String>[],
    );
  }
}

class _FixedPrefsController extends ResidencePreferencesController {
  _FixedPrefsController(this._prefs);
  final ResidencePreferences _prefs;

  @override
  Future<ResidencePreferences> build() async => _prefs;
}

void main() {
  group('SWR cache-first controller invariants', () {
    test(
      'stale cacheOnly hit returns immediately and triggers background refresh without skeleton',
      () async {
        final read = _StaleThenRefreshElectricityRead();
        final pendingLive =
            Completer<provenance.ReadResult<elec_sdk.ElectricityRemainder>>();
        read.pendingRefresh = pendingLive;

        final container = ProviderContainer(
          overrides: [
            thuKitElectricityReadProvider.overrideWith((ref) async => read),
          ],
        );
        addTearDown(container.dispose);

        final sub = container.listen(
          thuKitElectricityRemainderProvider,
          (_, _) {},
        );
        addTearDown(sub.close);

        // Phase 1: build() resolves immediately with stale cached value (31.4)
        // BEFORE live refresh completes!
        final initial = await container.read(
          thuKitElectricityRemainderProvider.future,
        );
        expect(initial.data.value, 31.4);
        expect(initial.metadata.freshness, provenance.CacheFreshness.stale);
        expect(read.policies, [provenance.ReadPolicy.cacheOnly]);

        // Phase 2: background refresh fires on next event-loop tick while keeping
        // cached value visible (AsyncLoading with hasValue == true!).
        await Future<void>.delayed(const Duration(milliseconds: 10));
        expect(read.policies, [
          provenance.ReadPolicy.cacheOnly,
          provenance.ReadPolicy.refresh,
        ]);
        final midState = container.read(thuKitElectricityRemainderProvider);
        expect(midState.isLoading, isTrue);
        expect(midState.hasValue, isTrue);
        expect(midState.value?.data.value, 31.4);

        // Phase 3: completing live refresh updates in-place to 99.8.
        pendingLive.complete(
          provenance.ReadResult(
            data: const elec_sdk.ElectricityRemainder(
              value: 99.8,
              updateTime: '2026-12-30 09:00',
            ),
            metadata: _liveMeta(DateTime.utc(2026, 12, 30, 1, 0)),
          ),
        );
        await Future<void>.delayed(Duration.zero);
        final finalState = container.read(thuKitElectricityRemainderProvider);
        expect(finalState.isLoading, isFalse);
        expect(finalState.value?.data.value, 99.8);
      },
    );

    test(
      'cacheOnly miss falls through to preferFreshCache; auth errors fail closed without retry',
      () async {
        final read = _StaleThenRefreshElectricityRead()
          ..cacheMissOnCacheOnly = true;
        final container = ProviderContainer(
          overrides: [
            thuKitElectricityReadProvider.overrideWith((ref) async => read),
          ],
        );
        addTearDown(container.dispose);

        final loaded = await container.read(
          thuKitElectricityRemainderProvider.future,
        );
        expect(loaded.data.value, 99.8);
        expect(read.policies, [
          provenance.ReadPolicy.cacheOnly,
          provenance.ReadPolicy.preferFreshCache,
        ]);

        // Auth failure MUST NOT be swallowed as a cache miss.
        expect(
          isSwrCacheMissError(
            const ThuKitFailure(service: 'electricity', code: 'session_required'),
          ),
          isFalse,
        );
        expect(
          isSwrCacheMissError(
            const ThuKitFailure(service: 'electricity', code: 'cache_miss'),
          ),
          isTrue,
        );
      },
    );

    test(
      'refresh failures across News, Registrar, and ServiceHall preserve cached values via toSwrError',
      () async {
        final newsRead = _SwrFailingNewsRead();
        final registrarRead = _SwrFailingRegistrarRead();
        final hallRead = _SwrFailingServiceHallRead();
        final container = ProviderContainer(
          overrides: [
            thuKitNewsReadProvider.overrideWith((ref) async => newsRead),
            thuKitRegistrarReadProvider.overrideWith((ref) async => registrarRead),
            thuKitServiceHallReadProvider.overrideWith((ref) async => hallRead),
          ],
        );
        addTearDown(container.dispose);

        await container.read(thuKitNewsFeedProvider.future);
        await container.read(thuKitGradesProvider.future);
        await container.read(thuKitThosPendingProvider.future);
        await container.read(thuKitThosServicesProvider.future);

        newsRead.failNext = true;
        registrarRead.failNext = true;
        hallRead.failNext = true;

        await container.read(thuKitNewsFeedProvider.notifier).refresh();
        await container.read(thuKitGradesProvider.notifier).refresh();
        await container.read(thuKitThosPendingProvider.notifier).refresh();
        await container.read(thuKitThosServicesProvider.notifier).refresh();

        for (final state in [
          container.read(thuKitNewsFeedProvider),
          container.read(thuKitGradesProvider),
          container.read(thuKitThosPendingProvider),
          container.read(thuKitThosServicesProvider),
        ]) {
          expect(state.hasError, isTrue);
          expect(
            state.hasValue,
            isTrue,
            reason: 'SWR refresh failure MUST preserve previously loaded data',
          );
        }
      },
    );

    testWidgets(
      'ServiceGlancePreview renders stale shared provider data with stale pill instead of skeleton',
      (tester) async {
        final read = _StaleThenRefreshElectricityRead();
        final pendingLive =
            Completer<provenance.ReadResult<elec_sdk.ElectricityRemainder>>();
        read.pendingRefresh = pendingLive;

        final container = ProviderContainer(
          overrides: [
            thuKitElectricityReadProvider.overrideWith((ref) async => read),
          ],
        );
        addTearDown(container.dispose);

        // Prime shared provider with stale cached electricity value (31.4).
        await container.read(thuKitElectricityRemainderProvider.future);

        await tester.pumpWidget(
          UncontrolledProviderScope(
            container: container,
            child: MaterialApp(
              theme: ThudoTheme.dark(),
              home: Scaffold(
                body: SizedBox(
                  width: 340,
                  child: ServiceCardHeaderContext(
                    title: '宿舍电费',
                    icon: Icons.bolt,
                    accent: Colors.amber,
                    compact: false,
                    child: const ServiceGlancePreview(
                      serviceId: 'electricity',
                      enabled: true,
                      autoRefresh: false,
                    ),
                  ),
                ),
              ),
            ),
          ),
        );
        await tester.pump();

        // Value from stale disk cache is rendered immediately (NO skeleton!),
        // alongside the stale pill (`过期 ...`), even while background refresh runs!
        expect(find.text('31.40'), findsOneWidget);
        expect(find.textContaining('过期'), findsOneWidget);

        // Finish pending refresh cleanly before teardown.
        pendingLive.complete(
          provenance.ReadResult(
            data: const elec_sdk.ElectricityRemainder(
              value: 50.0,
              updateTime: '2026-12-30 09:00',
            ),
            metadata: _liveMeta(DateTime.utc(2026, 12, 30, 1, 0)),
          ),
        );
        await tester.pumpAndSettle();
        expect(find.text('50.00'), findsOneWidget);
      },
    );

    testWidgets(
      'peekLaundryForHome only executes ReadPolicy.cacheOnly when provider is uninitialized',
      (tester) async {
        final spy = _SpyLaundryGateway();
        const prefs = ResidencePreferences(
          laundryBuilding: LaundryBuildingPreference(
            provider: 'haier',
            buildingId: 'b1',
            buildingName: '紫荆1号楼',
          ),
        );
        late WidgetRef capturedRef;
        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              thuKitLaundryReadProvider.overrideWith((ref) async => spy),
              residencePreferencesProvider.overrideWith(
                () => _FixedPrefsController(prefs),
              ),
            ],
            child: Consumer(
              builder: (context, ref, _) {
                capturedRef = ref;
                return const SizedBox.shrink();
              },
            ),
          ),
        );
        await tester.pump();

        final result = await peekLaundryForHome(capturedRef);
        expect(result, isNull);
        expect(spy.roomPolicies, [laundry_sdk.ReadPolicy.cacheOnly]);
      },
    );
  });
}
