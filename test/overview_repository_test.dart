import 'package:flutter_test/flutter_test.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart' show Color;
import 'package:thudo/data/overview_repository.dart';
import 'package:thudo/features/overview/overview_data.dart';
import 'package:thudo/src/rust/api/campus.dart' as campus_api;
import 'package:thudo/src/rust/api/schedule.dart' as schedule_api;

void main() {
  test(
    'requires an injected source instead of falling back to demo data',
    () async {
      final repository = OverviewRepository();

      await expectLater(
        repository.load(),
        throwsA(
          isA<OverviewRepositoryException>().having(
            (error) => error.reason,
            'reason',
            OverviewRepositoryFailure.loaderNotConfigured,
          ),
        ),
      );
    },
  );

  test('maps a Rust overview payload without inventing service data', () async {
    String? requestedDate;
    final today = DateFormat('yyyy-MM-dd').format(DateTime.now());
    final repository = OverviewRepository(
      loader: ({required date}) async {
        requestedDate = date;
        return campus_api.CampusOverviewFacadeDto(
          requestedDate: today,
          source: 'live',
          status: 'ready',
          overview: campus_api.CampusOverviewDto(
            date: today,
            generatedAt: '2026-09-11T08:00:00Z',
            semester: '2026-fall',
            courseCount: 1,
            pendingTodoCount: 1,
            completedTodoCount: 0,
            todaySchedule: [
              campus_api.CampusScheduleDto(
                id: 'course-1',
                title: '数据结构',
                kind: 'course',
                startsAt: '${today}T08:00:00+08:00',
                endsAt: '${today}T09:35:00+08:00',
                allDay: false,
                location: '六教 315',
              ),
            ],
            upcomingTodos: [
              campus_api.CampusTodoDto(
                id: 'todo-1',
                title: '提交作业',
                description: null,
                status: 'pending',
                priority: 'high',
                dueAt: '${today}T18:00:00+08:00',
                courseId: null,
                createdAt: '${today}T08:00:00+08:00',
                updatedAt: '${today}T08:00:00+08:00',
              ),
            ],
            nextSchedule: null,
          ),
          sectionErrors: campus_api.CampusOverviewSectionErrorsDto(
            todos: 'unavailable',
          ),
        );
      },
    );

    final overview = await repository.load();

    expect(requestedDate, matches(RegExp(r'^\d{4}-\d{2}-\d{2}$')));
    expect(overview.semesterLabel, '2026 · 秋季学期');
    expect(overview.source, OverviewSource.live);
    expect(overview.freshness, OverviewFreshness.ready);
    expect(overview.courses.single.title, '数据结构');
    expect(overview.todos.single.title, '提交作业');
    expect(overview.sectionErrors.todos, '请稍后再试');
  });

  test('propagates source failures to the async controller', () async {
    final repository = OverviewRepository(
      loader: ({required date}) async => throw StateError('source unavailable'),
    );

    expect(repository.load(), throwsA(isA<StateError>()));
  });

  test('accepts stale cache data while preserving its provenance', () async {
    final today = DateFormat('yyyy-MM-dd').format(DateTime.now());
    final repository = OverviewRepository(
      loader: ({required date}) async => campus_api.CampusOverviewFacadeDto(
        requestedDate: today,
        source: 'cache',
        status: 'stale',
        overview: campus_api.CampusOverviewDto(
          date: today,
          generatedAt: '2026-09-10T08:00:00Z',
          semester: null,
          courseCount: 0,
          pendingTodoCount: 0,
          completedTodoCount: 0,
          todaySchedule: [],
          upcomingTodos: [],
          nextSchedule: null,
        ),
      ),
    );

    final overview = await repository.load();

    expect(overview.source, OverviewSource.cache);
    expect(overview.freshness, OverviewFreshness.stale);
  });

  test('rejects a response for a different requested date', () async {
    final previousDate = DateFormat(
      'yyyy-MM-dd',
    ).format(DateTime.now().subtract(const Duration(days: 1)));
    final repository = OverviewRepository(
      loader: ({required date}) async => campus_api.CampusOverviewFacadeDto(
        requestedDate: previousDate,
        source: 'live',
        status: 'ready',
        overview: campus_api.CampusOverviewDto(
          date: previousDate,
          generatedAt: '${previousDate}T08:00:00Z',
          courseCount: 0,
          pendingTodoCount: 0,
          completedTodoCount: 0,
          todaySchedule: const [],
          upcomingTodos: const [],
        ),
      ),
    );

    await expectLater(
      repository.load(),
      throwsA(
        isA<OverviewRepositoryException>().having(
          (error) => error.reason,
          'reason',
          OverviewRepositoryFailure.dateMismatch,
        ),
      ),
    );
  });

  test('rejects stale status when the source claims to be live', () async {
    final today = DateFormat('yyyy-MM-dd').format(DateTime.now());
    final repository = OverviewRepository(
      loader: ({required date}) async => campus_api.CampusOverviewFacadeDto(
        requestedDate: today,
        source: 'live',
        status: 'stale',
        overview: campus_api.CampusOverviewDto(
          date: today,
          generatedAt: '${today}T08:00:00Z',
          courseCount: 0,
          pendingTodoCount: 0,
          completedTodoCount: 0,
          todaySchedule: const [],
          upcomingTodos: const [],
        ),
      ),
    );

    await expectLater(
      repository.load(),
      throwsA(
        isA<OverviewRepositoryException>().having(
          (error) => error.reason,
          'reason',
          OverviewRepositoryFailure.invalidStatus,
        ),
      ),
    );
  });

  test('does not map an error envelope into empty overview data', () async {
    final repository = OverviewRepository(
      loader: ({required date}) async =>
          const campus_api.CampusOverviewFacadeDto(
            requestedDate: '2026-09-11',
            source: 'live',
            status: 'error',
            error: 'server detail must stay outside the view model',
          ),
    );

    expect(
      repository.load(),
      throwsA(
        isA<OverviewRepositoryException>().having(
          (error) => error.reason,
          'reason',
          OverviewRepositoryFailure.sourceError,
        ),
      ),
    );
  });

  test(
    'rejects the legacy demo source instead of rendering it as live data',
    () async {
      final repository = OverviewRepository(
        loader: ({required date}) async =>
            const campus_api.CampusOverviewFacadeDto(
              requestedDate: '2026-09-11',
              source: 'demo',
              status: 'ready',
              overview: campus_api.CampusOverviewDto(
                date: '2026-09-11',
                generatedAt: '2026-09-11T08:00:00Z',
                semester: '2026-fall',
                courseCount: 1,
                pendingTodoCount: 0,
                completedTodoCount: 0,
                todaySchedule: [],
                upcomingTodos: [],
                nextSchedule: null,
              ),
            ),
      );

      await expectLater(
        repository.load(),
        throwsA(
          isA<OverviewRepositoryException>().having(
            (error) => error.reason,
            'reason',
            OverviewRepositoryFailure.invalidSource,
          ),
        ),
      );
    },
  );

  test(
    'rejects malformed records even when the envelope claims ready',
    () async {
      final today = DateFormat('yyyy-MM-dd').format(DateTime.now());
      final repository = OverviewRepository(
        loader: ({required date}) async => campus_api.CampusOverviewFacadeDto(
          requestedDate: today,
          source: 'live',
          status: 'ready',
          overview: campus_api.CampusOverviewDto(
            date: today,
            generatedAt: '${today}T08:00:00Z',
            courseCount: 0,
            pendingTodoCount: 0,
            completedTodoCount: 0,
            todaySchedule: [
              campus_api.CampusScheduleDto(
                id: 'schedule-1',
                title: '被替换的课程',
                kind: 'unknown',
                startsAt: '${today}T08:00:00+08:00',
                endsAt: '${today}T09:35:00+08:00',
                allDay: false,
              ),
            ],
            upcomingTodos: const [],
            nextSchedule: null,
          ),
        ),
      );

      await expectLater(
        repository.load(),
        throwsA(
          isA<OverviewRepositoryException>().having(
            (error) => error.reason,
            'reason',
            OverviewRepositoryFailure.invalidPayload,
          ),
        ),
      );
    },
  );

  test(
    'does not treat an empty default timestamp as a ready overview',
    () async {
      final today = DateFormat('yyyy-MM-dd').format(DateTime.now());
      final repository = OverviewRepository(
        loader: ({required date}) async => campus_api.CampusOverviewFacadeDto(
          requestedDate: today,
          source: 'live',
          status: 'ready',
          overview: campus_api.CampusOverviewDto(
            date: today,
            generatedAt: '',
            courseCount: 0,
            pendingTodoCount: 0,
            completedTodoCount: 0,
            todaySchedule: const [],
            upcomingTodos: const [],
            nextSchedule: null,
          ),
        ),
      );

      await expectLater(
        repository.load(),
        throwsA(
          isA<OverviewRepositoryException>().having(
            (error) => error.reason,
            'reason',
            OverviewRepositoryFailure.invalidPayload,
          ),
        ),
      );
    },
  );

  test('requires RFC3339 timestamps and non-empty linked IDs', () async {
    final today = DateFormat('yyyy-MM-dd').format(DateTime.now());
    final repository = OverviewRepository(
      loader: ({required date}) async => campus_api.CampusOverviewFacadeDto(
        requestedDate: today,
        source: 'live',
        status: 'ready',
        overview: campus_api.CampusOverviewDto(
          date: today,
          generatedAt: today,
          courseCount: 1,
          pendingTodoCount: 0,
          completedTodoCount: 0,
          todaySchedule: [
            campus_api.CampusScheduleDto(
              id: 'schedule-1',
              title: '课程',
              kind: 'course',
              startsAt: today,
              endsAt: null,
              allDay: false,
              courseId: '',
            ),
          ],
          upcomingTodos: const [],
          nextSchedule: null,
        ),
      ),
    );

    await expectLater(
      repository.load(),
      throwsA(
        isA<OverviewRepositoryException>().having(
          (error) => error.reason,
          'reason',
          OverviewRepositoryFailure.invalidPayload,
        ),
      ),
    );
  });

  test(
    'cached overview keeps registrar event classes while excluding deadlines and reminders',
    () async {
      final now = DateTime.utc(2026, 12, 15, 4); // 2026-12-15 12:00 CST
      const today = '2026-12-15';
      const tomorrow = '2026-12-16';
      final repository = OverviewRepository(
        clock: () => now,
        peekLoader: ({required date}) async {
          expect(date, today);
          return campus_api.CampusOverviewFacadeDto(
            requestedDate: today,
            source: 'cache',
            status: 'ready',
            overview: campus_api.CampusOverviewDto(
              date: today,
              generatedAt: '${today}T03:30:00Z',
              semester: '2026-2027-1',
              courseCount: 9,
              pendingTodoCount: 0,
              completedTodoCount: 0,
              todaySchedule: const [
                campus_api.CampusScheduleDto(
                  id: 'reg-morning',
                  title: '软件工程',
                  kind: 'event',
                  startsAt: '${today}T00:00:00Z',
                  endsAt: '${today}T01:35:00Z',
                  allDay: false,
                  location: '六教 6A201',
                ),
                campus_api.CampusScheduleDto(
                  id: 'reg-evening',
                  title: '编译原理',
                  kind: 'event',
                  startsAt: '${today}T11:20:00Z',
                  endsAt: '${today}T12:55:00Z',
                  allDay: false,
                  location: '三教 2102',
                ),
                campus_api.CampusScheduleDto(
                  id: 'exam-1',
                  title: '期中考试',
                  kind: 'exam',
                  startsAt: '${today}T06:00:00Z',
                  endsAt: '${today}T08:00:00Z',
                  allDay: false,
                  location: '一教 101',
                ),
                campus_api.CampusScheduleDto(
                  id: 'deadline-1',
                  title: '实验报告截止',
                  kind: 'deadline',
                  startsAt: '${today}T15:59:00Z',
                  allDay: false,
                ),
                campus_api.CampusScheduleDto(
                  id: 'reminder-1',
                  title: '带学生证',
                  kind: 'reminder',
                  startsAt: '${today}T05:00:00Z',
                  allDay: false,
                ),
              ],
              upcomingTodos: const [],
              nextSchedule: null,
            ),
          );
        },
        cachedScheduleLoader: () async =>
            const campus_api.CampusSemesterScheduleDto(
              semester: '2026-2027-1',
              stage: 'undergraduate',
              firstDay: '2026-09-14',
              lastDay: '2027-01-17',
              weekCount: 18,
              currentWeek: 14,
              source: 'cache',
              status: 'ready',
              generatedAt: '${today}T03:30:00Z',
              events: [
                campus_api.CampusScheduleDto(
                  id: 'tmr-evening',
                  title: '明天晚课',
                  kind: 'event',
                  startsAt: '${tomorrow}T11:20:00Z',
                  endsAt: '${tomorrow}T12:55:00Z',
                  allDay: false,
                  location: '六教 6B301',
                ),
                campus_api.CampusScheduleDto(
                  id: 'tmr-morning',
                  title: '明天早课',
                  kind: 'course',
                  startsAt: '${tomorrow}T00:00:00Z',
                  endsAt: '${tomorrow}T01:35:00Z',
                  allDay: false,
                  location: '一教 205',
                ),
                campus_api.CampusScheduleDto(
                  id: 'tmr-reminder',
                  title: '明天提醒',
                  kind: 'reminder',
                  startsAt: '${tomorrow}T04:00:00Z',
                  allDay: false,
                ),
              ],
            ),
      );

      final cached = await repository.loadCached();
      expect(cached, isNotNull);
      expect(cached!.source, OverviewSource.cache);
      expect(cached.courses.map((c) => c.title), ['软件工程', '编译原理', '期中考试']);
      expect(
        upcomingCourses(cached.courses, now: now).map((c) => c.title),
        ['编译原理', '期中考试'],
      );
      expect(cached.courses[2].isExam, isTrue);

      final tomorrowCourses = await repository.loadCachedTomorrowCourses();
      expect(tomorrowCourses.map((c) => c.title), ['明天早课', '明天晚课']);
      expect(tomorrowCourses.first.startTime, '08:00');
      expect(tomorrowCourses.last.startTime, '19:20');
    },
  );

  test(
    'replaces an already-ended cached nextSchedule with the next upcoming class',
    () async {
      final now = DateTime.utc(2026, 12, 15, 4); // 2026-12-15 12:00 CST
      const today = '2026-12-15';
      const endedMorning = campus_api.CampusScheduleDto(
        id: 'reg-morning',
        title: '软件工程',
        kind: 'event',
        startsAt: '${today}T00:00:00Z', // 08:00 CST
        endsAt: '${today}T01:35:00Z', // 09:35 CST (already ended)
        allDay: false,
        location: '六教 6A201',
      );
      const afternoon = campus_api.CampusScheduleDto(
        id: 'reg-afternoon',
        title: '编译原理',
        kind: 'event',
        startsAt: '${today}T07:20:00Z', // 15:20 CST
        endsAt: '${today}T08:55:00Z', // 16:55 CST
        allDay: false,
        location: '三教 2102',
      );
      final repository = OverviewRepository(
        clock: () => now,
        peekLoader: ({required date}) async =>
            campus_api.CampusOverviewFacadeDto(
              requestedDate: today,
              source: 'cache',
              status: 'ready',
              overview: const campus_api.CampusOverviewDto(
                date: today,
                generatedAt: '${today}T00:05:00Z',
                semester: '2026-2027-1',
                courseCount: 2,
                pendingTodoCount: 0,
                completedTodoCount: 0,
                todaySchedule: [endedMorning, afternoon],
                upcomingTodos: [],
                // Raw overview-v1 caches the morning class as nextSchedule.
                nextSchedule: endedMorning,
              ),
            ),
      );

      final cached = await repository.loadCached();
      expect(cached, isNotNull);
      expect(cached!.nextSchedule?.title, '编译原理');
      expect(cached.nextSchedule?.startTime, '15:20');
    },
  );

  test(
    'loadCachedScheduleSnapshot overlays local workspace edits, deletions, courseId links, and currentWeek',
    () async {
      final now = DateTime.utc(2026, 12, 15, 4); // 2026-12-15 12:00 CST
      const today = '2026-12-15';
      const tomorrow = '2026-12-16';
      final repository = OverviewRepository(
        clock: () => now,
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
                generatedAt: '${today}T03:00:00Z',
                events: [
                  campus_api.CampusScheduleDto(
                    id: 'edited-today',
                    title: '中国式现代化（已改教室）',
                    kind: 'course',
                    startsAt: '${today}T07:20:00Z',
                    endsAt: '${today}T08:55:00Z',
                    allDay: false,
                    location: '一教 205',
                    courseId: 'learn-course-42',
                  ),
                  campus_api.CampusScheduleDto(
                    id: 'tmr-1',
                    title: '算法设计',
                    kind: 'course',
                    startsAt: '${tomorrow}T00:00:00Z',
                    endsAt: '${tomorrow}T01:35:00Z',
                    allDay: false,
                    location: '六教 6A101',
                  ),
                ],
              ),
              courses: [],
              links: [
                schedule_api.ScheduleCourseLinkDto(
                  eventId: 'edited-today',
                  courseId: 'learn-course-42',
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

      final snapshot = await repository.loadCachedScheduleSnapshot(
        overviewDate: today,
        overlayToday: true,
      );
      expect(snapshot, isNotNull);
      expect(snapshot!.replaceTodayCourses, isTrue);
      expect(snapshot.todayCourses.single.title, '中国式现代化（已改教室）');
      expect(snapshot.todayCourses.single.courseId, 'learn-course-42');
      expect(snapshot.nextSchedule?.title, '中国式现代化（已改教室）');
      expect(snapshot.tomorrowCourses.single.title, '算法设计');
      expect(snapshot.currentWeek, 14);
      expect(snapshot.weekCount, 18);

      // Local deletion of today's only class replaces today with an empty list.
      final deletedRepo = OverviewRepository(
        clock: () => now,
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
                generatedAt: '${today}T03:00:00Z',
                events: [],
              ),
              courses: [],
              links: [],
              removedEvents: [
                campus_api.CampusScheduleDto(
                  id: 'deleted-class',
                  title: '已删除课程',
                  kind: 'course',
                  startsAt: '${today}T07:20:00Z',
                  endsAt: '${today}T08:55:00Z',
                  allDay: false,
                ),
              ],
              conflictIds: [],
            ),
      );
      final deletedSnapshot = await deletedRepo.loadCachedScheduleSnapshot(
        overviewDate: today,
        overlayToday: true,
      );
      expect(deletedSnapshot, isNotNull);
      expect(deletedSnapshot!.replaceTodayCourses, isTrue);
      expect(deletedSnapshot.todayCourses, isEmpty);
      expect(deletedSnapshot.nextSchedule, isNull);
    },
  );

  test(
    'isCourseOngoingAt dynamically tracks start/end boundaries for cached courses',
    () {
      final course = Course(
        startTime: '15:20',
        endTime: '16:55',
        title: '编译原理',
        location: '三教 2102',
        accent: const Color(0xFF3C6EA8),
        isCurrent: false,
        endsAt: DateTime.utc(2026, 12, 15, 16, 55),
      );
      expect(
        isCourseOngoingAt(course, DateTime.utc(2026, 12, 15, 15, 19)),
        isFalse,
      );
      expect(
        isCourseOngoingAt(course, DateTime.utc(2026, 12, 15, 15, 20)),
        isTrue,
      );
      expect(
        isCourseOngoingAt(course, DateTime.utc(2026, 12, 15, 16, 0)),
        isTrue,
      );
      expect(
        isCourseOngoingAt(course, DateTime.utc(2026, 12, 15, 16, 55)),
        isFalse,
      );
    },
  );
}
