import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:thudo/data/overview_repository.dart'
    show OverviewReader, overviewReadMetaOf;
import 'package:thudo/data/thukit_failure.dart';
import 'package:thudo/data/thukit_overview_repository.dart';
import 'package:thudo/features/overview/overview_data.dart' as ui;
import 'package:thudo/state/overview_controller.dart';
import 'package:thukit/overview.dart' as sdk;
import 'package:thukit/read.dart' as provenance;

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
      final repository = ThuKitOverviewRepository(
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
      expect(value.sectionErrors.services, isNot('请稍后再试'));
      expect(value.sectionErrors.schedule, isNull);
      final meta = overviewReadMetaOf(value);
      expect(meta, isNotNull);
      expect(meta!.courseCount, 2);
      expect(meta.completedTodoCount, 0);
      expect(meta.coverage, provenance.ReadCoverage.partialCompletionUnconfirmed);
    },
  );

  test(
    'preserves refreshFailureCode on refreshError and section failure details',
    () async {
      final repository = ThuKitOverviewRepository(
        clock: () => now,
        read: ({required date, required policy}) async => sdk.ReadResult(
          data: sdk.DailyOverview(
            date: '2026-09-26',
            semester: '2026-2027-1',
            courseCount: 4,
            pendingTodoCount: 1,
            completedTodoCount: 3,
            todaySchedule: const [],
            upcomingTodos: const [],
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
            source: provenance.ReadSource.persistentCache,
            freshness: provenance.CacheFreshness.stale,
            observedAt: now,
            coverage: provenance.ReadCoverage.partialCompletionUnconfirmed,
            refreshFailureCode: 'network_unavailable',
          ),
        ),
      );

      final value = await repository.loadCached();
      expect(value, isNotNull);
      expect(value!.refreshError, '概览网络连接失败，请稍后重试');
      expect(value.sectionErrors.services, '网上服务大厅网络连接失败，请稍后重试');
      final meta = overviewReadMetaOf(value);
      expect(meta?.courseCount, 4);
      expect(meta?.completedTodoCount, 3);
      expect(meta?.refreshFailureCode, 'network_unavailable');
    },
  );

  test(
    'explicit refresh uses live-only policy and keeps request date bound',
    () async {
      final repository = ThuKitOverviewRepository(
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
    final repository = ThuKitOverviewRepository(
      clock: () => now,
      read: ({required date, required policy}) async => result(
        source: provenance.ReadSource.clientCache,
        freshness: provenance.CacheFreshness.fresh,
        date: '2026-09-27',
      ),
    );
    await expectLater(repository.load(), throwsStateError);
  });

  test(
    'includes cached event and exam schedule records while filtering out reminders and deadlines',
    () async {
      final repository = ThuKitOverviewRepository(
        clock: () => now,
        read: ({required date, required policy}) async => sdk.ReadResult(
          data: sdk.DailyOverview(
            date: '2026-09-26',
            semester: '2026-2027-1',
            courseCount: 2,
            pendingTodoCount: 0,
            completedTodoCount: 0,
            todaySchedule: [
              sdk.OverviewSchedule(
                title: '操作系统',
                kind: sdk.OverviewScheduleKind.event,
                startsAtUtc: DateTime.utc(2026, 9, 26, 11, 20),
                endsAtUtc: DateTime.utc(2026, 9, 26, 12, 55),
                allDay: false,
                location: '三教 2102',
              ),
              sdk.OverviewSchedule(
                title: '数据结构期中考试',
                kind: sdk.OverviewScheduleKind.exam,
                startsAtUtc: DateTime.utc(2026, 9, 26, 6, 0),
                endsAtUtc: DateTime.utc(2026, 9, 26, 8, 0),
                allDay: false,
                location: '六教 6A201',
              ),
              sdk.OverviewSchedule(
                title: '作业截止',
                kind: sdk.OverviewScheduleKind.deadline,
                startsAtUtc: DateTime.utc(2026, 9, 26, 15, 59),
                endsAtUtc: null,
                allDay: false,
                location: null,
              ),
              sdk.OverviewSchedule(
                title: '带校园卡',
                kind: sdk.OverviewScheduleKind.reminder,
                startsAtUtc: DateTime.utc(2026, 9, 26, 5, 0),
                endsAtUtc: null,
                allDay: false,
                location: null,
              ),
            ],
            upcomingTodos: const [],
            nextSchedule: null,
            sectionFailures: const sdk.OverviewSectionFailures(
              courses: false,
              schedule: false,
              todos: false,
              services: false,
              updates: false,
            ),
          ),
          metadata: provenance.ReadMetadata(
            source: provenance.ReadSource.persistentCache,
            freshness: provenance.CacheFreshness.fresh,
            observedAt: now,
            coverage: provenance.ReadCoverage.complete,
          ),
        ),
      );

      final cached = await repository.loadCached();
      expect(cached, isNotNull);
      expect(cached!.courses.map((c) => c.title), ['操作系统', '数据结构期中考试']);
      expect(cached.courses.last.isExam, isTrue);
    },
  );

  test(
    'replaces an already-ended cached nextSchedule with the next upcoming class',
    () async {
      final midday = DateTime.utc(2026, 9, 26, 4); // 2026-09-26 12:00 CST
      final endedMorning = sdk.OverviewSchedule(
        title: '早八课',
        kind: sdk.OverviewScheduleKind.event,
        startsAtUtc: DateTime.utc(2026, 9, 26, 0, 0), // 08:00 CST
        endsAtUtc: DateTime.utc(2026, 9, 26, 1, 35), // 09:35 CST
        allDay: false,
        location: '六教 6A101',
      );
      final afternoon = sdk.OverviewSchedule(
        title: '下午课',
        kind: sdk.OverviewScheduleKind.event,
        startsAtUtc: DateTime.utc(2026, 9, 26, 7, 20), // 15:20 CST
        endsAtUtc: DateTime.utc(2026, 9, 26, 8, 55), // 16:55 CST
        allDay: false,
        location: '一教 205',
      );
      final repository = ThuKitOverviewRepository(
        clock: () => midday,
        read: ({required date, required policy}) async => sdk.ReadResult(
          data: sdk.DailyOverview(
            date: '2026-09-26',
            semester: '2026-2027-1',
            courseCount: 2,
            pendingTodoCount: 0,
            completedTodoCount: 0,
            todaySchedule: [endedMorning, afternoon],
            upcomingTodos: const [],
            nextSchedule: endedMorning,
            sectionFailures: const sdk.OverviewSectionFailures(
              courses: false,
              schedule: false,
              todos: false,
              services: false,
              updates: false,
            ),
          ),
          metadata: provenance.ReadMetadata(
            source: provenance.ReadSource.persistentCache,
            freshness: provenance.CacheFreshness.fresh,
            observedAt: midday,
            coverage: provenance.ReadCoverage.complete,
          ),
        ),
      );

      final cached = await repository.loadCached();
      expect(cached, isNotNull);
      expect(cached!.nextSchedule?.title, '下午课');
      expect(cached.nextSchedule?.startTime, '15:20');
    },
  );

  test(
    'formats semesterLabel and rejects unknown coverage or negative counts',
    () async {
      final repository = ThuKitOverviewRepository(
        clock: () => now,
        read: ({required date, required policy}) async => sdk.ReadResult(
          data: sdk.DailyOverview(
            date: '2026-09-26',
            semester: '2026-spring',
            courseCount: 1,
            pendingTodoCount: 0,
            completedTodoCount: 0,
            todaySchedule: const [],
            upcomingTodos: const [],
            nextSchedule: null,
            sectionFailures: const sdk.OverviewSectionFailures(
              courses: false,
              schedule: false,
              todos: false,
              services: false,
              updates: false,
            ),
          ),
          metadata: provenance.ReadMetadata(
            source: provenance.ReadSource.live,
            freshness: provenance.CacheFreshness.notApplicable,
            observedAt: now,
            coverage: provenance.ReadCoverage.complete,
          ),
        ),
      );
      final mapped = await repository.load();
      expect(mapped.semesterLabel, '2026 · 春季学期');

      final unknownCoverageRepo = ThuKitOverviewRepository(
        clock: () => now,
        read: ({required date, required policy}) async => sdk.ReadResult(
          data: sdk.DailyOverview(
            date: '2026-09-26',
            semester: '2026-spring',
            courseCount: 1,
            pendingTodoCount: 0,
            completedTodoCount: 0,
            todaySchedule: const [],
            upcomingTodos: const [],
            nextSchedule: null,
            sectionFailures: const sdk.OverviewSectionFailures(
              courses: true,
              schedule: false,
              todos: false,
              services: false,
              updates: false,
            ),
          ),
          metadata: provenance.ReadMetadata(
            source: provenance.ReadSource.live,
            freshness: provenance.CacheFreshness.notApplicable,
            observedAt: now,
            coverage: provenance.ReadCoverage.unknown,
          ),
        ),
      );
      await expectLater(unknownCoverageRepo.load(), throwsStateError);
    },
  );

  test(
    'OverviewController.refresh surfaces specific ThuKitFailure message on cached fallback',
    () async {
      final cachedData = ui.OverviewData(
        generatedAt: now,
        date: '2026-09-26',
        source: ui.OverviewSource.cache,
        freshness: ui.OverviewFreshness.ready,
      );
      final container = ProviderContainer(
        overrides: [
          overviewRepositoryProvider.overrideWithValue(
            _StubOverviewReader(
              cached: cachedData,
              refreshError: const ThuKitFailure(
                service: 'overview',
                code: 'session_expired',
              ),
            ),
          ),
        ],
      );
      addTearDown(container.dispose);

      final initial = await container.read(overviewProvider.future);
      expect(initial.source, ui.OverviewSource.cache);

      await container.read(overviewProvider.notifier).refresh(force: true);
      final afterRefresh = container.read(overviewProvider).value;
      expect(afterRefresh, isNotNull);
      expect(afterRefresh!.isRefreshing, isFalse);
      expect(
        afterRefresh.refreshError,
        contains(
          thuKitErrorMessage(
            const ThuKitFailure(service: 'overview', code: 'session_expired'),
          ),
        ),
      );
      expect(afterRefresh.refreshError, contains('当前显示上次成功读取的内容'));
    },
  );
}

class _StubOverviewReader implements OverviewReader {
  const _StubOverviewReader({required this.cached, required this.refreshError});

  final ui.OverviewData cached;
  final Object refreshError;

  @override
  Future<ui.OverviewData?> loadCached() async => cached;

  @override
  Future<ui.OverviewData> load() async => cached;

  @override
  Future<ui.OverviewData> refresh() async => throw refreshError;
}
