import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shuimuli/data/laundry_read.dart';
import 'package:shuimuli/data/residence_preferences.dart';
import 'package:shuimuli/features/overview/widgets/residence_settings_dialog.dart';
import 'package:shuimuli/state/campus_auth_controller.dart';
import 'package:shuimuli/state/tsinghua_kit_laundry_controller.dart';
import 'package:tsinghua_kit/laundry.dart' as sdk;

void main() {
  testWidgets('signed-out users can configure laundry without room fields', (
    tester,
  ) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          campusAuthProvider.overrideWith(_SignedOutAuthController.new),
          tsinghuaKitLaundryReadProvider.overrideWith(
            (ref) async => _LaundryGateway(),
          ),
        ],
        child: MaterialApp(
          home: Builder(
            builder: (context) => Scaffold(
              body: Center(
                child: TextButton(
                  onPressed: () => showDialog<void>(
                    context: context,
                    builder: (_) => const ResidenceSettingsDialog(
                      initialValue: ResidencePreferences(
                        dormitory: DormitoryLocationPreference(
                          building: '紫荆公寓 1 号楼',
                          floor: '3',
                          room: '321',
                        ),
                      ),
                    ),
                  ),
                  child: const Text('设置'),
                ),
              ),
            ),
          ),
        ),
      ),
    );

    await tester.tap(find.text('设置'));
    await tester.pumpAndSettle();

    expect(find.text('默认洗衣位置'), findsOneWidget);
    expect(find.text('洗衣服务商'), findsNothing);
    expect(find.text('洗衣区域'), findsOneWidget);
    expect(find.byType(TextFormField), findsNothing);
    expect(find.text('宿舍楼'), findsNothing);
    expect(find.text('楼层'), findsNothing);
    expect(find.text('房间'), findsNothing);
    expect(find.text('保存默认楼栋'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}

class _SignedOutAuthController extends CampusAuthController {
  @override
  Future<CampusAuthState> build() async =>
      const CampusAuthState.signedOut(username: 'cached-account');
}

class _LaundryGateway implements LaundryReadGateway {
  @override
  Future<List<sdk.LaundryProviderOption>> providers() async => const [
    sdk.LaundryProviderOption(key: 'jieli', label: '洁丽'),
  ];

  @override
  Future<List<sdk.LaundryBuildingGroup>> buildings(String provider) async =>
      const [];

  @override
  Future<sdk.LaundryRoomsReport> rooms({
    required String provider,
    required String buildingId,
  }) => throw UnimplementedError();
}
