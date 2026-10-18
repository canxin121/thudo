import 'dart:async';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shuimuli/data/campus_clock.dart';
import 'package:shuimuli/data/overview_repository.dart';
import 'package:shuimuli/features/overview/overview_data.dart';
import 'package:shuimuli/src/rust/api/campus.dart';
import 'package:shuimuli/state/overview_controller.dart';

const original = OverviewData(
  source: OverviewSource.live,
  greeting: 'old',
  pendingTodoCount: 3,
);
const updated = OverviewData(
  source: OverviewSource.live,
  greeting: 'new',
  pendingTodoCount: 5,
);

class Repository extends OverviewRepository {
  OverviewData value = original;
  OverviewData? cached;
  int loads = 0;
  int refreshes = 0;
  Completer<OverviewData>? pending;
  @override
  Future<OverviewData?> loadCached() async => cached;
  @override
  Future<OverviewData> load() async {
    loads++;
    return value;
  }

  @override
  Future<OverviewData> refresh() async {
    refreshes++;
    return pending?.future ?? value;
  }
}

ProviderContainer containerFor(Repository repository) {
  final container = ProviderContainer(
    overrides: [overviewRepositoryProvider.overrideWithValue(repository)],
  );
  container.listen(overviewProvider, (_, _) {});
  addTearDown(container.dispose);
  return container;
}

void main() {
  test(
    'experience overview local snapshot does not wait for live loading',
    () async {
      final repository = Repository()
        ..cached = const OverviewData(
          source: OverviewSource.cache,
          freshness: OverviewFreshness.stale,
          greeting: 'cached',
        );
      final container = containerFor(repository);
      expect(
        (await container.read(overviewProvider.future)).greeting,
        'cached',
      );
      expect(repository.loads, 0);
    },
  );

  test(
    'experience overview refresh shares one request and preserves usable content',
    () async {
      final repository = Repository()..pending = Completer<OverviewData>();
      final container = containerFor(repository);
      await container.read(overviewProvider.future);
      final controller = container.read(overviewProvider.notifier);
      final a = controller.refresh();
      final b = controller.refresh();
      expect(identical(a, b), isTrue);
      expect(repository.refreshes, 1);
      expect(container.read(overviewProvider).requireValue.greeting, 'old');
      expect(
        container.read(overviewProvider).requireValue.isRefreshing,
        isTrue,
      );
      repository.pending!.complete(updated);
      await a;
      expect(container.read(overviewProvider).requireValue.greeting, 'new');
      expect(
        container.read(overviewProvider).requireValue.isRefreshing,
        isFalse,
      );
    },
  );

  test(
    'experience overview failed refresh retains original provenance with warning',
    () async {
      final repository = Repository()..pending = Completer<OverviewData>();
      final container = containerFor(repository);
      await container.read(overviewProvider.future);
      final refresh = container.read(overviewProvider.notifier).refresh();
      repository.pending!.completeError(StateError('fixture outage'));
      await refresh;
      final value = container.read(overviewProvider).requireValue;
      expect(value.greeting, 'old');
      expect(value.source, OverviewSource.live);
      expect(value.refreshError, isNotNull);
      expect(value.isRefreshing, isFalse);
    },
  );

  test(
    'experience overview automatic refresh uses cache-aware reader not force refresh',
    () async {
      final repository = Repository();
      final container = containerFor(repository);
      await container.read(overviewProvider.future);
      await container.read(overviewProvider.notifier).refresh(force: false);
      expect(repository.loads, 2);
      expect(repository.refreshes, 0);
    },
  );

  test(
    'experience overview replaced provider ignores late refresh result',
    () async {
      final repository = Repository()..pending = Completer<OverviewData>();
      final container = containerFor(repository);
      await container.read(overviewProvider.future);
      final old = container.read(overviewProvider.notifier).refresh();
      repository.value = const OverviewData(
        source: OverviewSource.live,
        greeting: 'different account',
      );
      container.invalidate(overviewProvider);
      await container.read(overviewProvider.future);
      repository.pending!.complete(updated);
      await old;
      expect(
        container.read(overviewProvider).requireValue.greeting,
        'different account',
      );
    },
  );

  test(
    'experience campus date and deadlines are independent of travel timezone',
    () {
      final now = DateTime.parse('2026-09-21T18:00:00Z');
      expect(campusDate(now), '2026-09-22');
      expect(
        campusDeadlineLabel(DateTime.parse('2026-09-22T01:00:00Z'), now),
        '今天 09:00',
      );
      expect(
        campusDeadlineLabel(DateTime.parse('2026-09-23T01:00:00Z'), now),
        '明天 09:00',
      );
      expect(
        campusDeadlineLabel(DateTime.parse('2026-09-21T01:00:00Z'), now),
        '昨天 09:00',
      );
      expect(
        campusDeadlineLabel(DateTime.parse('2026-10-01T01:00:00Z'), now),
        '10月1日 09:00',
      );
    },
  );

  test(
    'experience repository uses campus day and retains generated timestamp',
    () async {
      final now = DateTime.parse('2026-09-21T18:00:00Z');
      String? requested;
      final repository = OverviewRepository(
        clock: () => now,
        loader: ({required date}) async {
          requested = date;
          return CampusOverviewFacadeDto(
            requestedDate: date,
            source: 'live',
            status: 'ready',
            overview: CampusOverviewDto(
              date: date,
              generatedAt: now.toIso8601String(),
              courseCount: 0,
              pendingTodoCount: 0,
              completedTodoCount: 0,
              todaySchedule: const [],
              upcomingTodos: const [],
            ),
          );
        },
      );
      final value = await repository.load();
      expect(requested, '2026-09-22');
      expect(value.generatedAt, now);
      expect(value.pendingTodoCount, 0);
      expect(value.greeting, '夜深了，同学');
    },
  );
}
