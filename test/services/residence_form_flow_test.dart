import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shuimuli/data/laundry_read.dart';
import 'package:shuimuli/data/residence_catalog.dart';
import 'package:shuimuli/data/residence_preferences.dart';
import 'package:shuimuli/features/overview/widgets/residence_settings_dialog.dart';
import 'package:shuimuli/state/campus_auth_controller.dart';
import 'package:shuimuli/state/residence_preferences_controller.dart';
import 'package:shuimuli/state/tsinghua_kit_laundry_controller.dart';
import 'package:tsinghua_kit/laundry.dart' as sdk;

import '../support/inspection_rendering.dart';

const _initial = ResidencePreferences(
  dormitory: DormitoryLocationPreference(
    building: '紫荆4号楼',
    buildingId: 'zijing-4',
    floor: '3',
    room: '321',
  ),
  laundryBuilding: LaundryBuildingPreference(
    provider: 'jieli',
    buildingId: 'ldycs8x',
    catalogId: 'zijing-4',
    buildingName: '紫荆4号楼',
    roomName: '三层洗衣房',
  ),
);

void main() {
  testWidgets(
    'fixed residence selection can be saved while a directory is offline',
    (tester) async {
      final gateway = _LaundryGateway()..failBuildings = true;
      final (:preferences, :auth, :boundary) = await _openDialog(
        tester,
        gateway,
      );
      expect(find.textContaining('部分楼栋目录暂时无法更新'), findsNothing);
      expect(find.byType(CheckboxListTile), findsNothing);
      expect(find.byType(TextFormField), findsNothing);
      expect(find.text('洗衣服务商'), findsNothing);
      await tester.tap(find.text('保存位置'));
      await tester.pumpAndSettle();
      expect(find.byType(ResidenceSettingsDialog), findsNothing);
      expect(preferences.saved?.dormitory?.buildingId, 'zijing-4');
      expect(preferences.saved?.dormitory?.floor, '3');
      expect(preferences.saved?.dormitory?.room, '321');
      expect(preferences.saved?.laundryBuilding?.roomName, isNull);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'fixed selectors fit narrow windows and persist the chosen building ID',
    (tester) async {
      final gateway = _LaundryGateway()..failBuildings = true;
      final (:preferences, :auth, :boundary) = await _openDialog(
        tester,
        gateway,
        width: 320,
        textScale: 1.25,
      );
      expect(gateway.buildingReads, 1);
      expect(find.textContaining('部分楼栋目录暂时无法更新'), findsNothing);
      await tester.ensureVisible(find.text('宿舍楼'));
      await tester.pumpAndSettle();
      await tester.tap(find.byType(DropdownButtonFormField<String>));
      await tester.pumpAndSettle();
      await tester.tap(find.text('紫荆5号楼').last);
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      await captureInspection(tester, boundary, 'residence-form-mobile');
      await tester.tap(find.text('保存位置'));
      await tester.pumpAndSettle();
      expect(preferences.saved?.laundryBuilding?.buildingId, 'mg1d2lz');
      expect(preferences.saved?.dormitory?.buildingId, 'zijing-5');
      expect(preferences.saved?.laundryBuilding?.roomName, isNull);
    },
  );

  testWidgets('selecting only an area cannot clear a saved location', (
    tester,
  ) async {
    final (:preferences, :auth, :boundary) = await _openDialog(
      tester,
      _LaundryGateway(),
    );
    await tester.tap(find.byType(DropdownButtonFormField<ResidenceArea>));
    await tester.pumpAndSettle();
    await tester.tap(find.text('南区').last);
    await tester.pumpAndSettle();
    await tester.tap(find.text('保存位置'));
    await tester.pumpAndSettle();
    expect(find.text('请选择楼栋'), findsOneWidget);
    expect(preferences.saved, isNull);
    expect(tester.takeException(), isNull);
  });

  testWidgets('location draft cannot be saved after switching accounts', (
    tester,
  ) async {
    final (:preferences, :auth, :boundary) = await _openDialog(
      tester,
      _LaundryGateway(),
    );
    auth.switchAccount('different-example-account');
    await tester.pumpAndSettle();
    await tester.tap(find.text('保存位置'));
    await tester.pumpAndSettle();
    expect(find.text('登录账户已变化，请重新打开位置设置。'), findsOneWidget);
    expect(preferences.saved, isNull);
    expect(tester.takeException(), isNull);
  });
}

Future<({_Preferences preferences, _Auth auth, GlobalKey boundary})>
_openDialog(
  WidgetTester tester,
  _LaundryGateway gateway, {
  double width = 390,
  double textScale = 1,
}) async {
  final loadedFont = await loadInspectionFonts(tester);
  addTearDown(() => tester.binding.setSurfaceSize(null));
  await tester.binding.setSurfaceSize(Size(width, 844));
  final preferences = _Preferences();
  final auth = _Auth();
  final boundary = GlobalKey();
  final container = ProviderContainer(
    overrides: [
      campusAuthProvider.overrideWith(() => auth),
      residencePreferencesProvider.overrideWith(() => preferences),
      tsinghuaKitLaundryReadProvider.overrideWith((ref) async => gateway),
    ],
  );
  addTearDown(container.dispose);
  await container.read(campusAuthProvider.future);
  await container.read(residencePreferencesProvider.future);
  await tester.pumpWidget(
    UncontrolledProviderScope(
      container: container,
      child: RepaintBoundary(
        key: boundary,
        child: MaterialApp(
          debugShowCheckedModeBanner: false,
          theme: inspectionMaterialTheme(loadedFont),
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(
              context,
            ).copyWith(textScaler: TextScaler.linear(textScale)),
            child: child!,
          ),
          home: Builder(
            builder: (context) => Scaffold(
              body: Center(
                child: FilledButton(
                  onPressed: () => showDialog<void>(
                    context: context,
                    builder: (_) =>
                        const ResidenceSettingsDialog(initialValue: _initial),
                  ),
                  child: const Text('位置设置'),
                ),
              ),
            ),
          ),
        ),
      ),
    ),
  );
  await tester.tap(find.text('位置设置'));
  await tester.pumpAndSettle();
  return (preferences: preferences, auth: auth, boundary: boundary);
}

class _Auth extends CampusAuthController {
  @override
  Future<CampusAuthState> build() async => const CampusAuthState(
    phase: CampusAuthPhase.authenticated,
    username: 'example-account',
  );

  void switchAccount(String username) {
    state = AsyncData(
      CampusAuthState(phase: CampusAuthPhase.authenticated, username: username),
    );
  }
}

class _Preferences extends ResidencePreferencesController {
  ResidencePreferences? saved;

  @override
  Future<ResidencePreferences> build() async => _initial;

  @override
  Future<void> save(ResidencePreferences value) async {
    saved = value;
    state = AsyncData(value);
  }
}

class _LaundryGateway implements LaundryReadGateway {
  bool failBuildings = false;
  int buildingReads = 0;

  @override
  Future<List<sdk.LaundryProviderOption>> providers() async => const [
    sdk.LaundryProviderOption(key: 'jieli', label: '洁丽'),
  ];

  @override
  Future<List<sdk.LaundryBuildingGroup>> buildings(String provider) async {
    buildingReads++;
    if (failBuildings) throw StateError('Synthetic offline directory');
    return [
      sdk.LaundryBuildingGroup(
        key: 'example',
        label: '示例公寓南区公共洗衣服务',
        buildings: const [
          sdk.LaundryBuilding(id: 'ldycs8x', name: '紫荆4号楼', provider: 'jieli'),
        ],
      ),
    ];
  }

  @override
  Future<sdk.LaundryRoomsReport> rooms({
    required String provider,
    required String buildingId,
  }) => throw UnimplementedError();
}
