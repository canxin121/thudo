import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shuimuli/data/tsinghua_kit_classrooms_read.dart';
import 'package:shuimuli/data/tsinghua_kit_failure.dart';
import 'package:shuimuli/state/tsinghua_kit_classrooms_controller.dart';
import 'package:tsinghua_kit/classrooms.dart' as sdk;
import 'package:tsinghua_kit/read.dart' as provenance;

provenance.ReadMetadata _metadata() => provenance.ReadMetadata(
  source: provenance.ReadSource.live,
  freshness: provenance.CacheFreshness.notApplicable,
  observedAt: DateTime.utc(2026, 9, 26, 8),
  coverage: provenance.ReadCoverage.complete,
);

class _FakeClassroomsRead implements TsinghuaKitClassroomsRead {
  int buildingReads = 0;
  Object? Function(String operation)? failureFor;

  @override
  Future<provenance.ReadResult<sdk.ClassroomBuildings>> buildings() async {
    buildingReads++;
    final failure = failureFor?.call('buildings');
    if (failure != null) throw failure;
    return provenance.ReadResult(
      data: sdk.ClassroomBuildings(
        items: const [
          sdk.ClassroomBuilding(name: '三教', defaultWeek: 2),
          sdk.ClassroomBuilding(name: '六教'),
        ],
      ),
      metadata: _metadata(),
    );
  }

  @override
  Future<provenance.ReadResult<sdk.ClassroomAvailability>> availability({
    required sdk.ClassroomBuildingReference building,
    int? week,
  }) =>
      throw UnimplementedError('building references come from a real read');
}

ProviderContainer _containerFor(_FakeClassroomsRead read) {
  final container = ProviderContainer(
    overrides: [
      tsinghuaKitClassroomsReadProvider.overrideWith((ref) async => read),
    ],
  );
  addTearDown(container.dispose);
  return container;
}

void main() {
  test('the building directory loads once and refreshes explicitly', () async {
    final read = _FakeClassroomsRead();
    final container = _containerFor(read);

    final loaded = await container.read(
      tsinghuaKitClassroomBuildingsProvider.future,
    );
    expect(loaded.data.items.map((item) => item.name), ['三教', '六教']);
    expect(loaded.data.items.first.defaultWeek, 2);
    expect(read.buildingReads, 1);

    await container
        .read(tsinghuaKitClassroomBuildingsProvider.notifier)
        .refresh();
    expect(read.buildingReads, 2);
  });

  test('a classroom session failure maps through the shared code table',
      () async {
    final read = _FakeClassroomsRead();
    read.failureFor = (operation) => operation == 'buildings'
        ? const TsinghuaKitFailure(
            service: 'classrooms',
            code: 'session_required',
          )
        : null;
    final container = _containerFor(read);

    Object? thrown;
    try {
      await container.read(tsinghuaKitClassroomBuildingsProvider.future);
    } on Object catch (error) {
      thrown = error;
    }
    expect(thrown, isA<TsinghuaKitFailure>());
    expect(classroomsFailureMessage(thrown!), '请先完成统一认证');
    expect(
      classroomsFailureMessage(StateError('raw detail')),
      '教室信息读取失败，请稍后重试',
    );
  });
}
