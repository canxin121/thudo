import 'package:thukit/core.dart' as sdk;
import 'package:flutter_test/flutter_test.dart';
import 'package:thudo/data/registrar_repository.dart';
import 'package:thudo/data/semester_schedule_repository.dart';

void main() {
  test('accepts a complete live semester schedule', () async {
    final gateway = _FakeSemesterScheduleGateway(_report());

    final result = await SemesterScheduleRepository(gateway: gateway).load();

    expect(result.stage, 'graduate');
    expect(result.events.single.title, '数据库原理');
    expect(gateway.calls, 1);
  });

  test('accepts a verified empty semester and stale cache envelope', () {
    final empty = _report(events: const [], source: 'cache', status: 'stale');

    expect(validateSemesterSchedule(empty).events, isEmpty);
  });

  test('rejects duplicate event ids instead of dropping a record', () {
    final event = _event();
    final report = _report(events: [event, event]);

    expect(
      () => validateSemesterSchedule(report),
      throwsA(
        isA<RegistrarRepositoryException>().having(
          (error) => error.failure,
          'failure',
          RegistrarRepositoryFailure.invalidPayload,
        ),
      ),
    );
  });

  test('rejects an event outside the proven semester date range', () {
    final report = _report(
      events: [_event(startsAt: '2026-09-28T08:00:00+08:00')],
    );

    expect(
      () => validateSemesterSchedule(report),
      throwsA(isA<RegistrarRepositoryException>()),
    );
  });

  test('rejects a week count that does not match the date range', () {
    final report = _report(weekCount: 3);

    expect(
      () => validateSemesterSchedule(report),
      throwsA(isA<RegistrarRepositoryException>()),
    );
  });
}

class _FakeSemesterScheduleGateway implements ScheduleWorkspaceGateway {
  _FakeSemesterScheduleGateway(this.response);

  final SemesterScheduleModel response;
  int calls = 0;

  @override
  Future<SemesterScheduleModel> loadSemesterSchedule({sdk.ReadPolicy? policy}) async {
    calls++;
    return response;
  }

  @override
  Future<ScheduleWorkspace> loadScheduleWorkspace({sdk.ReadPolicy? policy}) =>
      throw UnimplementedError();

  @override
  Future<ScheduleWorkspace> saveScheduleEvent(ScheduleEdit input) =>
      throw UnimplementedError();

  @override
  Future<ScheduleWorkspace> changeScheduleEvent({
    required String eventId,
    required String scope,
    required String action,
  }) => throw UnimplementedError();

  @override
  Future<ScheduleWorkspace> linkScheduleCourse({
    required String eventId,
    String? courseId,
    bool automatic = false,
  }) => throw UnimplementedError();
}

SemesterScheduleModel _report({
  List<ScheduleEventModel>? events,
  String source = 'live',
  String status = 'ready',
  int weekCount = 2,
}) {
  return SemesterScheduleModel(
    semester: '2026-2027-1',
    stage: 'graduate',
    firstDay: '2026-09-14',
    lastDay: '2026-09-27',
    weekCount: weekCount,
    currentWeek: 1,
    generatedAt: '2026-09-19T00:00:00Z',
    source: source,
    status: status,
    error: status == 'stale' ? '当前显示已验证缓存' : null,
    events: events ?? [_event()],
  );
}

ScheduleEventModel _event({
  String id = 'course-1',
  String startsAt = '2026-09-14T08:00:00+08:00',
}) {
  return ScheduleEventModel(
    id: id,
    title: '数据库原理',
    kind: 'course',
    startsAt: startsAt,
    endsAt: '2026-09-14T09:35:00+08:00',
    allDay: false,
    location: '一教 101',
    courseId: 'db-1',
    description: '教师',
  );
}
