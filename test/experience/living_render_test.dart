import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:forui/forui.dart';
import 'package:shuimuli/data/residence_preferences.dart';
import 'package:shuimuli/features/overview/overview_data.dart';
import 'package:shuimuli/features/overview/pages/overview_destination_pages.dart';
import 'package:shuimuli/features/services/widgets/campus_card_balance_trend.dart';
import 'package:shuimuli/features/services/widgets/electricity_payment_trend.dart';

import '../support/inspection_rendering.dart';

void main() {
  testWidgets(
    'settings keeps residence values and actions readable on small screens',
    (tester) async {
      final font = await loadInspectionFonts(tester);
      final boundary = GlobalKey();
      addTearDown(() => tester.binding.setSurfaceSize(null));
      await tester.binding.setSurfaceSize(const Size(390, 844));
      var laundryOpens = 0;
      Widget build(double textScale, {String? residenceError}) =>
          RepaintBoundary(
            key: boundary,
            child: MaterialApp(
              debugShowCheckedModeBanner: false,
              theme: inspectionMaterialTheme(font),
              builder: (context, child) => MediaQuery(
                data: MediaQuery.of(
                  context,
                ).copyWith(textScaler: TextScaler.linear(textScale)),
                child: child!,
              ),
              home: FTheme(
                data: inspectionForuiTheme(font),
                platform: FPlatformVariant.macOS,
                child: Scaffold(
                  body: SettingsPage(
                    data: const OverviewData(
                      source: OverviewSource.live,
                      semesterLabel: '示例 · 秋季学期',
                    ),
                    accountLabel: '演示同学',
                    residencePreferences: const ResidencePreferences(
                      dormitory: DormitoryLocationPreference(
                        building: '示例公寓 1 号楼',
                        floor: '3',
                        room: '321',
                      ),
                      laundryBuilding: LaundryBuildingPreference(
                        provider: 'jieli',
                        buildingId: 'example-building',
                        buildingName: '示例公寓 1 号楼',
                        roomName: '三层洗衣房',
                      ),
                    ),
                    residencePreferencesError: residenceError,
                    onOpenLaundry: () => laundryOpens++,
                    onCustomize: () {},
                  ),
                ),
              ),
            ),
          );
      await tester.pumpWidget(build(1));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      await captureInspection(tester, boundary, 'settings-mobile');
      await tester.ensureVisible(find.text('常住位置'));
      await tester.pumpAndSettle();
      await captureInspection(tester, boundary, 'settings-residence-mobile');
      expect(find.text('示例公寓 1 号楼 · 3 层 · 321 室'), findsOneWidget);
      expect(find.text('示例公寓 1 号楼 · 三层洗衣房'), findsOneWidget);

      await tester.binding.setSurfaceSize(const Size(320, 844));
      await tester.pumpWidget(build(1.4));
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.byTooltip('查看洗衣设备'));
      await tester.tap(find.byTooltip('查看洗衣设备'));
      expect(laundryOpens, 1);
      expect(tester.takeException(), isNull);

      await tester.pumpWidget(build(1, residenceError: '位置读取失败，请重新设置'));
      await tester.pumpAndSettle();
      expect(find.text('位置读取失败，请重新设置'), findsOneWidget);
      expect(find.text('示例公寓 1 号楼 · 3 层 · 321 室'), findsNothing);
      expect(find.text('尚未设置宿舍楼、楼层或房间'), findsNothing);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'finance trends render with readable labels at mobile and large text sizes',
    (tester) async {
      final font = await loadInspectionFonts(tester);
      final boundary = GlobalKey();
      final day = DateTime.utc(2026, 10, 1, 8);
      final balances = [10000, 8650, 7300, 17300, 14900, 13800];
      final payments = [20.0, 30.0, 20.0, 50.0, 30.0];
      addTearDown(() => tester.binding.setSurfaceSize(null));
      await tester.binding.setSurfaceSize(const Size(390, 844));
      Widget build(double scale) => RepaintBoundary(
        key: boundary,
        child: MaterialApp(
          debugShowCheckedModeBanner: false,
          theme: inspectionMaterialTheme(font),
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(
              context,
            ).copyWith(textScaler: TextScaler.linear(scale)),
            child: child!,
          ),
          home: Scaffold(
            appBar: AppBar(title: const Text('流水趋势 · 演示')),
            body: ListView(
              padding: const EdgeInsets.all(20),
              children: [
                CampusCardBalanceTrend(
                  points: [
                    for (final (index, balance) in balances.indexed)
                      CampusCardBalanceTrendPoint(
                        campusTime: day.add(Duration(hours: index * 4)),
                        balanceCents: BigInt.from(balance),
                      ),
                  ],
                ),
                const SizedBox(height: 20),
                ElectricityPaymentTrend(
                  points: [
                    for (final (index, amount) in payments.indexed)
                      ElectricityPaymentTrendPoint(
                        campusTime: day.add(Duration(days: index * 10)),
                        amount: amount,
                      ),
                  ],
                ),
              ],
            ),
          ),
        ),
      );
      await tester.pumpWidget(build(1));
      await tester.pumpAndSettle();
      expect(find.text('余额走势'), findsOneWidget);
      expect(find.text('缴费金额走势'), findsOneWidget);
      expect(tester.takeException(), isNull);
      await captureInspection(tester, boundary, 'finance-trends-mobile');
      await tester.binding.setSurfaceSize(const Size(320, 844));
      await tester.pumpWidget(build(1.4));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    },
  );
}
