import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:thudo/core/design_system/thudo_theme.dart';
import 'package:thudo/core/service_data_sync.dart';
import 'package:thudo/data/residence_preferences.dart';
import 'package:thudo/features/services/laundry_page.dart';
import 'package:thudo/state/residence_preferences_controller.dart';
import 'package:thudo/state/thukit_laundry_controller.dart';
import 'package:thukit/laundry.dart' as sdk;

const _residence = ResidencePreferences(
  dormitory: DormitoryLocationPreference(
    building: '紫荆公寓 1 号楼',
    floor: '3',
    room: '321',
  ),
  laundryBuilding: LaundryBuildingPreference(
    provider: 'jieli',
    buildingId: 'building-17',
    buildingName: '紫荆公寓 1 号楼洗衣房',
  ),
);

final _report = sdk.LaundryRoomsReport(
  provider: 'jieli',
  rooms: [
    sdk.LaundryRoom(
      name: '一层洗衣房',
      machines: const [
        sdk.LaundryMachine(
          name: '01 号机',
          kind: '洗衣机',
          room: '东侧',
          status: sdk.LaundryStatus.idle,
          etaMinutes: null,
        ),
        sdk.LaundryMachine(
          name: '02 号机',
          kind: '洗衣机',
          room: '西侧',
          status: sdk.LaundryStatus.working,
          etaMinutes: 15,
        ),
      ],
    ),
  ],
  failedCategories: const ['vendor-private-category'],
  fetchedAt: DateTime.utc(2026, 10, 3, 7, 30),
);

void main() {
  testWidgets('unreadable laundry preference stays an error and can retry', (
    tester,
  ) async {
    final controller = _FailingResidenceController();
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          residencePreferencesProvider.overrideWith(() => controller),
          preferredLaundryRoomsProvider.overrideWith((ref) async => null),
        ],
        child: MaterialApp(
          theme: ThudoTheme.light(),
          home: const LaundryPage(),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.textContaining('已保存的位置暂时无法读取'), findsOneWidget);
    expect(find.text('先设置常用洗衣楼栋'), findsNothing);
    expect(controller.loads, 1);
    await tester.tap(find.text('重试'));
    await tester.pumpAndSettle();
    expect(controller.loads, 2);
    expect(find.text('先设置常用洗衣楼栋'), findsOneWidget);
    expect(find.textContaining('已保存的位置暂时无法读取'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('laundry page summarizes confirmed devices on a narrow screen', (
    tester,
  ) async {
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.binding.setSurfaceSize(const Size(390, 844));
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          residencePreferencesProvider.overrideWith(
            _ResidencePreferencesController.new,
          ),
          preferredLaundryRoomsProvider.overrideWith((ref) async => _report),
        ],
        child: MaterialApp(
          theme: ThudoTheme.light(),
          home: const LaundryPage(),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('空闲 1 / 运行中 1 / 总计 2'), findsOneWidget);
    expect(find.text('空闲'), findsOneWidget);
    expect(find.text('使用中'), findsAtLeastNWidgets(1));
    expect(find.text('洗衣机'), findsNWidgets(3));
    expect(find.text('01 号机'), findsOneWidget);
    expect(find.text('剩 15 分钟'), findsOneWidget);
    expect(find.textContaining('部分设备状态暂时无法读取'), findsOneWidget);
    expect(find.text('vendor-private-category'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'laundry page refresh notifies ServiceDataSyncBus without infinite invalidation',
    (tester) async {
      var loads = 0;
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            residencePreferencesProvider.overrideWith(
              _ResidencePreferencesController.new,
            ),
            preferredLaundryRoomsProvider.overrideWith((ref) async {
              loads++;
              return _report;
            }),
          ],
          child: MaterialApp(
            theme: ThudoTheme.light(),
            home: const LaundryPage(),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(loads, 1);

      final beforeRev = ServiceDataSyncBus.instance.revisionOf('laundry');
      await tester.tap(find.byTooltip('刷新设备状态'));
      await tester.pumpAndSettle();

      expect(loads, 2);
      expect(
        ServiceDataSyncBus.instance.revisionOf('laundry'),
        greaterThan(beforeRev),
      );
      expect(tester.takeException(), isNull);
    },
  );
}

class _ResidencePreferencesController extends ResidencePreferencesController {
  @override
  Future<ResidencePreferences> build() async => _residence;
}

class _FailingResidenceController extends ResidencePreferencesController {
  int loads = 0;

  @override
  Future<ResidencePreferences> build() async {
    if (++loads == 1) throw const FormatException('Synthetic unreadable file');
    return const ResidencePreferences();
  }
}
