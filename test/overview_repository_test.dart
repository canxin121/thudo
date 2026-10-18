import 'package:flutter_test/flutter_test.dart';
import 'package:intl/intl.dart';
import 'package:shuimuli/data/overview_repository.dart';
import 'package:shuimuli/features/overview/overview_data.dart';
import 'package:shuimuli/src/rust/api/campus.dart' as campus_api;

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
}
