import 'package:flutter_test/flutter_test.dart';
import 'package:intl/intl.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:thudo/core/service_data_sync.dart';
import 'package:thudo/data/campus_runtime.dart';
import 'package:thudo/data/overview_repository.dart';
import 'package:thudo/features/overview/overview_data.dart';
import 'package:thudo/src/rust/api/campus.dart' as campus_api;
import 'package:thudo/src/rust/api/runtime.dart' as runtime_api;
import 'package:thudo/src/rust/api/schedule.dart' as schedule_api;
import 'package:thudo/state/overview_controller.dart';
import 'package:thudo/state/campus_auth_controller.dart';

class _FakeOverviewRepository extends OverviewRepository {
  _FakeOverviewRepository(this.value);

  final OverviewData value;

  @override
  Future<OverviewData> load() async => value;
}

class _RecordingRuntime implements CampusRuntimeGateway {
  _RecordingRuntime(this.payload);

  final campus_api.CampusOverviewFacadeDto payload;
  final requestedDates = <String>[];

  @override
  Future<runtime_api.CampusRuntimeStatusDto> status() async =>
      const runtime_api.CampusRuntimeStatusDto(
        state: 'authenticated',
        username: 'student',
        secondFactorMethods: [],
        overviewAvailable: true,
        automaticRecoveryEnabled: false,
      );

  @override
  Future<runtime_api.CampusRuntimeStatusDto> login({
    required String username,
    required String password,
    bool? graduate,
    bool stageSelectionExplicit = false,
    bool trustDevice = false,
    bool rememberCredentials = false,
  }) async => status();

  @override
  Future<runtime_api.CampusRuntimeStatusDto> sendSecondFactorCode({
    required String method,
  }) async => status();

  @override
  Future<runtime_api.CampusRuntimeStatusDto> completeSecondFactor({
    required String method,
    required String verificationCode,
  }) async => status();

  @override
  Future<campus_api.CampusOverviewFacadeDto> loadOverview({
    required String date,
  }) async {
    requestedDates.add(date);
    return payload;
  }

  @override
  Future<CampusGradeReport> loadGrades() async => throw UnimplementedError();

  @override
  Future<runtime_api.CampusRuntimeStatusDto> logout() async => status();
}

void main() {
  test(
    'overview provider reads and refreshes through the repository boundary',
    () async {
      const expected = OverviewData(
        greeting: '测试同学',
        semesterLabel: '2026 · 秋季学期',
      );
      final container = ProviderContainer(
        overrides: [
          overviewRepositoryProvider.overrideWithValue(
            _FakeOverviewRepository(expected),
          ),
        ],
      );
      addTearDown(container.dispose);

      final loaded = await container.read(overviewProvider.future);
      expect(loaded.greeting, expected.greeting);
      expect(loaded.semesterLabel, expected.semesterLabel);

      await container.read(overviewProvider.notifier).refresh();
      final refreshed = container.read(overviewProvider).value;
      expect(refreshed?.greeting, expected.greeting);
    },
  );

  test('overview provider calls the authenticated runtime loader', () async {
    final today = DateFormat('yyyy-MM-dd').format(DateTime.now());
    final payload = campus_api.CampusOverviewFacadeDto(
      requestedDate: today,
      source: 'live',
      status: 'ready',
      overview: campus_api.CampusOverviewDto(
        date: today,
        generatedAt: '${today}T08:00:00Z',
        semester: '2026-fall',
        courseCount: 1,
        pendingTodoCount: 0,
        completedTodoCount: 0,
        todaySchedule: [
          campus_api.CampusScheduleDto(
            id: 'runtime-course',
            title: '来自 Rust runtime',
            kind: 'course',
            startsAt: '${today}T08:00:00+08:00',
            endsAt: '${today}T09:35:00+08:00',
            allDay: false,
            location: '六教 315',
          ),
        ],
        upcomingTodos: [],
        nextSchedule: null,
      ),
    );
    final runtime = _RecordingRuntime(payload);
    final container = ProviderContainer(
      overrides: [campusRuntimeProvider.overrideWith((ref) async => runtime)],
    );
    addTearDown(container.dispose);

    final authentication = await container.read(campusAuthProvider.future);
    expect(authentication.isAuthenticated, isTrue);

    final loaded = await container.read(overviewProvider.future);

    expect(runtime.requestedDates, hasLength(1));
    expect(
      runtime.requestedDates.single,
      matches(RegExp(r'^\d{4}-\d{2}-\d{2}$')),
    );
    expect(loaded.source, OverviewSource.live);
    expect(loaded.courses.single.title, '来自 Rust runtime');
    expect(loaded.courses.single.location, '六教 315');
  });

  test(
    'overview controller shows cached registrar event courses immediately and hydrates cached tomorrow courses',
    () async {
      final now = DateTime.now();
      final today = DateFormat('yyyy-MM-dd').format(now);
      final tomorrow = DateFormat(
        'yyyy-MM-dd',
      ).format(now.add(const Duration(days: 1)));
      final repository = OverviewRepository(
        clock: () => now,
        peekLoader: ({required date}) async =>
            campus_api.CampusOverviewFacadeDto(
              requestedDate: today,
              source: 'cache',
              status: 'ready',
              overview: campus_api.CampusOverviewDto(
                date: today,
                generatedAt: '${today}T00:10:00Z',
                semester: '2026-2027-1',
                courseCount: 1,
                pendingTodoCount: 0,
                completedTodoCount: 0,
                todaySchedule: [
                  campus_api.CampusScheduleDto(
                    id: 'cached-event-course',
                    title: '数值分析',
                    kind: 'event',
                    startsAt: '${today}T11:20:00Z',
                    endsAt: '${today}T12:55:00Z',
                    allDay: false,
                    location: '六教 6A102',
                  ),
                ],
                upcomingTodos: const [],
                nextSchedule: null,
              ),
            ),
        cachedScheduleLoader: () async =>
            campus_api.CampusSemesterScheduleDto(
              semester: '2026-2027-1',
              stage: 'undergraduate',
              firstDay: '2026-09-14',
              lastDay: '2027-01-17',
              weekCount: 18,
              currentWeek: 14,
              source: 'cache',
              status: 'ready',
              generatedAt: '${today}T00:10:00Z',
              events: [
                campus_api.CampusScheduleDto(
                  id: 'cached-tmr-course',
                  title: '计算机网络',
                  kind: 'event',
                  startsAt: '${tomorrow}T00:00:00Z',
                  endsAt: '${tomorrow}T01:35:00Z',
                  allDay: false,
                  location: '三教 1101',
                ),
              ],
            ),
      );
      final container = ProviderContainer(
        overrides: [overviewRepositoryProvider.overrideWithValue(repository)],
      );
      addTearDown(container.dispose);

      // Keep the autoDispose provider alive while microtask hydration finishes.
      final sub = container.listen(overviewProvider, (_, _) {});
      addTearDown(sub.close);

      final initial = await container.read(overviewProvider.future);
      expect(initial.source, OverviewSource.cache);
      expect(initial.courses.single.title, '数值分析');

      await Future<void>.delayed(Duration.zero);
      final hydrated = container.read(overviewProvider).value;
      expect(hydrated, isNotNull);
      expect(hydrated!.tomorrowCourses.single.title, '计算机网络');
      expect(hydrated.currentWeek, 14);
      expect(hydrated.weekCount, 18);
    },
  );

  test(
    'overview controller overlays cached local schedule edits and courseId links without refresh',
    () async {
      final now = DateTime.utc(2026, 12, 15, 4); // 2026-12-15 12:00 CST
      const today = '2026-12-15';
      const tomorrow = '2026-12-16';
      final repository = OverviewRepository(
        clock: () => now,
        peekLoader: ({required date}) async =>
            const campus_api.CampusOverviewFacadeDto(
              requestedDate: today,
              source: 'cache',
              status: 'ready',
              overview: campus_api.CampusOverviewDto(
                date: today,
                generatedAt: '${today}T00:10:00Z',
                semester: '2026-2027-1',
                courseCount: 1,
                pendingTodoCount: 0,
                completedTodoCount: 0,
                todaySchedule: [
                  campus_api.CampusScheduleDto(
                    id: 'raw-event-1',
                    title: '原始课程名',
                    kind: 'event',
                    startsAt: '${today}T07:20:00Z',
                    endsAt: '${today}T08:55:00Z',
                    allDay: false,
                    location: '旧教室',
                  ),
                ],
                upcomingTodos: [],
                nextSchedule: null,
              ),
            ),
        cachedWorkspaceLoader: () async =>
            const schedule_api.ScheduleWorkspaceDto(
              schedule: campus_api.CampusSemesterScheduleDto(
                semester: '2026-2027-1',
                stage: 'undergraduate',
                firstDay: '2026-09-14',
                lastDay: '2027-01-17',
                weekCount: 18,
                currentWeek: 14,
                source: 'cache',
                status: 'ready',
                generatedAt: '${today}T01:00:00Z',
                events: [
                  campus_api.CampusScheduleDto(
                    id: 'raw-event-1',
                    title: '用户改名后的课程',
                    kind: 'course',
                    startsAt: '${today}T07:20:00Z',
                    endsAt: '${today}T08:55:00Z',
                    allDay: false,
                    location: '新教室 205',
                    courseId: 'learn-99',
                  ),
                  campus_api.CampusScheduleDto(
                    id: 'tmr-1',
                    title: '明日课程',
                    kind: 'course',
                    startsAt: '${tomorrow}T00:00:00Z',
                    endsAt: '${tomorrow}T01:35:00Z',
                    allDay: false,
                    location: '三教 1101',
                  ),
                ],
              ),
              courses: [],
              links: [
                schedule_api.ScheduleCourseLinkDto(
                  eventId: 'raw-event-1',
                  courseId: 'learn-99',
                  method: 'manual',
                  candidateIds: [],
                  locallyEdited: true,
                  seriesCount: 1,
                ),
              ],
              removedEvents: [],
              conflictIds: [],
            ),
      );
      final container = ProviderContainer(
        overrides: [overviewRepositoryProvider.overrideWithValue(repository)],
      );
      addTearDown(container.dispose);

      final sub = container.listen(overviewProvider, (_, _) {});
      addTearDown(sub.close);

      final initial = await container.read(overviewProvider.future);
      expect(initial.courses.single.title, '原始课程名');
      expect(initial.courses.single.courseId, isNull);

      await Future<void>.delayed(Duration.zero);
      final overlaid = container.read(overviewProvider).value;
      expect(overlaid, isNotNull);
      expect(overlaid!.courses.single.title, '用户改名后的课程');
      expect(overlaid.courses.single.location, '新教室 205');
      expect(overlaid.courses.single.courseId, 'learn-99');
      expect(overlaid.nextSchedule?.title, '用户改名后的课程');
      expect(overlaid.tomorrowCourses.single.title, '明日课程');
      expect(overlaid.currentWeek, 14);
      expect(overlaid.weekCount, 18);
    },
  );

  test(
    'overview controller re-hydrates today/tomorrow courses and week when ServiceDataSyncBus notifies schedule update',
    () async {
      final now = DateTime.utc(2026, 12, 15, 4); // 2026-12-15 12:00 CST
      const today = '2026-12-15';
      const tomorrow = '2026-12-16';
      campus_api.CampusSemesterScheduleDto? cachedSchedule;
      var overviewLoads = 0;

      final repository = OverviewRepository(
        clock: () => now,
        loader: ({required date}) async {
          overviewLoads++;
          return const campus_api.CampusOverviewFacadeDto(
            requestedDate: today,
            source: 'live',
            status: 'ready',
            overview: campus_api.CampusOverviewDto(
              date: today,
              generatedAt: '${today}T00:10:00Z',
              semester: '2026-2027-1',
              courseCount: 1,
              pendingTodoCount: 0,
              completedTodoCount: 0,
              todaySchedule: [
                campus_api.CampusScheduleDto(
                  id: 'live-event-1',
                  title: '初始课程',
                  kind: 'course',
                  startsAt: '${today}T07:20:00Z',
                  endsAt: '${today}T08:55:00Z',
                  allDay: false,
                  location: '旧教室',
                ),
              ],
              upcomingTodos: [],
              nextSchedule: null,
            ),
          );
        },
        cachedScheduleLoader: () async => cachedSchedule,
      );

      final container = ProviderContainer(
        overrides: [overviewRepositoryProvider.overrideWithValue(repository)],
      );
      addTearDown(container.dispose);

      final sub = container.listen(overviewProvider, (_, _) {});
      addTearDown(sub.close);

      final initial = await container.read(overviewProvider.future);
      expect(overviewLoads, 1);
      expect(initial.courses.single.title, '初始课程');
      expect(initial.tomorrowCourses, isEmpty);
      expect(initial.currentWeek, isNull);

      // Simulate SemesterSchedulePage updating Rust cache and notifying sync bus.
      cachedSchedule = const campus_api.CampusSemesterScheduleDto(
        semester: '2026-2027-1',
        stage: 'undergraduate',
        firstDay: '2026-09-14',
        lastDay: '2027-01-17',
        weekCount: 18,
        currentWeek: 15,
        source: 'live',
        status: 'ready',
        generatedAt: '${today}T01:30:00Z',
        events: [
          campus_api.CampusScheduleDto(
            id: 'live-event-1',
            title: '同步后的今日课程',
            kind: 'course',
            startsAt: '${today}T07:20:00Z',
            endsAt: '${today}T08:55:00Z',
            allDay: false,
            location: '六教 6A301',
          ),
          campus_api.CampusScheduleDto(
            id: 'tmr-sync-1',
            title: '同步后的明日课程',
            kind: 'course',
            startsAt: '${tomorrow}T00:00:00Z',
            endsAt: '${tomorrow}T01:35:00Z',
            allDay: false,
            location: '三教 2101',
          ),
        ],
      );
      ServiceDataSyncBus.instance.notifyUpdated('schedule');

      await Future<void>.delayed(Duration.zero);
      await Future<void>.delayed(Duration.zero);
      final synced = container.read(overviewProvider).value;
      expect(overviewLoads, 1);
      expect(synced, isNotNull);
      expect(synced!.courses.single.title, '同步后的今日课程');
      expect(synced.tomorrowCourses.single.title, '同步后的明日课程');
      expect(synced.currentWeek, 15);
      expect(synced.weekCount, 18);
    },
  );

  test(
    'overviewSemesterScheduleProvider reads cacheOnly first and falls back to preferFreshCache via campusRuntimeProvider',
    () async {
      final requestedPolicies = <RuntimeReadPolicy>[];
      const liveSchedule = campus_api.CampusSemesterScheduleDto(
        semester: '2026-2027-1',
        stage: 'undergraduate',
        firstDay: '2026-09-14',
        lastDay: '2027-01-17',
        weekCount: 18,
        currentWeek: 14,
        source: 'live',
        status: 'ready',
        generatedAt: '2026-12-15T01:00:00Z',
        events: [],
      );
      final gateway = _FakeSwrScheduleRuntime(
        onPolicy: (policy) {
          requestedPolicies.add(policy);
          if (policy == RuntimeReadPolicy.cacheOnly) {
            throw StateError('cache miss');
          }
          return liveSchedule;
        },
      );
      final container = ProviderContainer(
        overrides: [campusRuntimeProvider.overrideWith((_) async => gateway)],
      );
      addTearDown(container.dispose);

      final result = await container.read(
        overviewSemesterScheduleProvider.future,
      );
      expect(result?.currentWeek, 14);
      expect(requestedPolicies, [
        RuntimeReadPolicy.cacheOnly,
        RuntimeReadPolicy.preferFreshCache,
      ]);
    },
  );

  test(
    'overview controller re-hydrates cached overview/todos when ServiceDataSyncBus notifies learn update',
    () async {
      const today = '2026-12-15';
      var liveLoads = 0;
      var cachePeeks = 0;
      var cachedTodoTitle = '初始作业';
      final repository = OverviewRepository(
        clock: () => DateTime.utc(2026, 12, 15, 1),
        peekLoader: ({required date}) async {
          cachePeeks++;
          return campus_api.CampusOverviewFacadeDto(
            requestedDate: today,
            source: 'cache',
            status: 'ready',
            overview: campus_api.CampusOverviewDto(
              date: today,
              generatedAt: '${today}T00:10:00Z',
              semester: '2026-2027-1',
              courseCount: 0,
              pendingTodoCount: 1,
              completedTodoCount: 0,
              todaySchedule: [],
              upcomingTodos: [
                campus_api.CampusTodoDto(
                  id: 'hw-1',
                  title: cachedTodoTitle,
                  description: '课程：计算机网络',
                  status: 'pending',
                  priority: 'normal',
                  dueAt: '${today}T15:59:00Z',
                  courseId: null,
                  createdAt: '${today}T00:00:00Z',
                  updatedAt: '${today}T00:10:00Z',
                ),
              ],
              nextSchedule: null,
            ),
          );
        },
        loader: ({required date}) async {
          liveLoads++;
          throw StateError('should not call live loader');
        },
      );

      final container = ProviderContainer(
        overrides: [overviewRepositoryProvider.overrideWithValue(repository)],
      );
      addTearDown(container.dispose);

      final sub = container.listen(overviewProvider, (_, _) {});
      addTearDown(sub.close);

      final initial = await container.read(overviewProvider.future);
      expect(liveLoads, 0);
      expect(cachePeeks, 1);
      expect(initial.todos.single.title, '初始作业');

      cachedTodoTitle = '刷新后的学堂作业';
      ServiceDataSyncBus.instance.notifyUpdated('learn');

      await Future<void>.delayed(Duration.zero);
      await Future<void>.delayed(Duration.zero);
      final synced = container.read(overviewProvider).value;
      expect(liveLoads, 0);
      expect(cachePeeks, 2);
      expect(synced?.todos.single.title, '刷新后的学堂作业');
    },
  );
}

class _FakeSwrScheduleRuntime
    implements CampusRuntimeGateway, SwrPolicyRuntimeGateway {
  _FakeSwrScheduleRuntime({required this.onPolicy});

  final campus_api.CampusSemesterScheduleDto Function(RuntimeReadPolicy policy)
  onPolicy;

  @override
  Future<campus_api.CampusSemesterScheduleDto> loadSemesterScheduleWithPolicy(
    RuntimeReadPolicy policy,
  ) async => onPolicy(policy);

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}
