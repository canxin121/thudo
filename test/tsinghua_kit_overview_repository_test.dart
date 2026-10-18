import 'package:flutter_test/flutter_test.dart';
import 'package:shuimuli/data/tsinghua_kit_overview_repository.dart';
import 'package:shuimuli/features/overview/overview_data.dart' as ui;
import 'package:tsinghua_kit/overview.dart' as sdk;
import 'package:tsinghua_kit/read.dart' as provenance;

void main() {
  final now = DateTime.utc(2026, 9, 25, 16);

  sdk.ReadResult<sdk.DailyOverview> result({
    required provenance.ReadSource source,
    required provenance.CacheFreshness freshness,
    String date = '2026-09-26',
  }) => sdk.ReadResult(
    data: sdk.DailyOverview(
      date: date,
      semester: '2026-2027-1',
      courseCount: 2,
      pendingTodoCount: 1,
      completedTodoCount: 0,
      todaySchedule: [
        sdk.OverviewSchedule(
          title: '线性代数',
          kind: sdk.OverviewScheduleKind.course,
          startsAtUtc: DateTime.utc(2026, 9, 26),
          endsAtUtc: DateTime.utc(2026, 9, 26, 1, 40),
          allDay: false,
          location: '教学楼',
        ),
      ],
      upcomingTodos: [
        sdk.OverviewTodo(title: '作业一', dueAtUtc: DateTime.utc(2026, 9, 27)),
      ],
      nextSchedule: null,
      sectionFailures: const sdk.OverviewSectionFailures(
        courses: false,
        schedule: false,
        todos: false,
        services: true,
        updates: false,
      ),
    ),
    metadata: provenance.ReadMetadata(
      source: source,
      freshness: freshness,
      observedAt: now,
      coverage: provenance.ReadCoverage.partialCompletionUnconfirmed,
    ),
  );

  test(
    'cache-only overview preserves stale source and partial sections',
    () async {
      sdk.ReadPolicy? requestedPolicy;
      final repository = TsinghuaKitOverviewRepository(
        clock: () => now,
        read: ({required date, required policy}) async {
          expect(date, '2026-09-26');
          requestedPolicy = policy;
          return result(
            source: provenance.ReadSource.persistentCache,
            freshness: provenance.CacheFreshness.stale,
          );
        },
      );

      final value = await repository.loadCached();
      expect(requestedPolicy, sdk.ReadPolicy.cacheOnly);
      expect(value!.source, ui.OverviewSource.cache);
      expect(value.freshness, ui.OverviewFreshness.stale);
      expect(value.courses.single.startTime, '08:00');
      expect(value.todos.single.title, '作业一');
      expect(value.sectionErrors.services, isNotNull);
      expect(value.sectionErrors.schedule, isNull);
    },
  );

  test(
    'explicit refresh uses live-only policy and keeps request date bound',
    () async {
      final repository = TsinghuaKitOverviewRepository(
        clock: () => now,
        read: ({required date, required policy}) async {
          expect(policy, sdk.ReadPolicy.refresh);
          return result(
            source: provenance.ReadSource.live,
            freshness: provenance.CacheFreshness.notApplicable,
          );
        },
      );
      final value = await repository.refresh();
      expect(value.source, ui.OverviewSource.live);
      expect(value.freshness, ui.OverviewFreshness.ready);
    },
  );

  test('a result for another campus day is never displayed', () async {
    final repository = TsinghuaKitOverviewRepository(
      clock: () => now,
      read: ({required date, required policy}) async => result(
        source: provenance.ReadSource.clientCache,
        freshness: provenance.CacheFreshness.fresh,
        date: '2026-09-27',
      ),
    );
    await expectLater(repository.load(), throwsStateError);
  });
}
