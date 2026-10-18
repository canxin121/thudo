import 'package:flutter_test/flutter_test.dart';
import 'package:intl/intl.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shuimuli/data/campus_runtime.dart';
import 'package:shuimuli/data/overview_repository.dart';
import 'package:shuimuli/features/overview/overview_data.dart';
import 'package:shuimuli/src/rust/api/campus.dart' as campus_api;
import 'package:shuimuli/src/rust/api/runtime.dart' as runtime_api;
import 'package:shuimuli/state/overview_controller.dart';
import 'package:shuimuli/state/campus_auth_controller.dart';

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
}
