import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shuimuli/core/design_system/shuimuli_theme.dart';
import 'package:shuimuli/features/services/widgets/electricity_payment_trend.dart';

Widget _host(Widget child, {double textScale = 1}) => MaterialApp(
  theme: ShuimuliTheme.light(),
  home: MediaQuery(
    data: MediaQueryData(textScaler: TextScaler.linear(textScale)),
    child: Scaffold(
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(16),
        child: child,
      ),
    ),
  ),
);

void main() {
  test('ledger timestamps use campus wall time and reject invalid dates', () {
    final point = ElectricityPaymentTrendPoint.fromLedger(
      occurredAt: '2026/9/15 18:20:00',
      amount: 50,
    );

    expect(point?.campusTime, DateTime.utc(2026, 9, 15, 18, 20));
    expect(
      ElectricityPaymentTrendPoint.fromLedger(
        occurredAt: '2026-02-30 09:10:00',
        amount: 30,
      ),
      isNull,
    );
  });

  testWidgets('trend reports the range from confirmed payment points', (
    tester,
  ) async {
    await tester.pumpWidget(
      _host(
        ElectricityPaymentTrend(
          points: [
            ElectricityPaymentTrendPoint(
              campusTime: DateTime.utc(2026, 8, 30, 9, 10),
              amount: 30,
            ),
            ElectricityPaymentTrendPoint(
              campusTime: DateTime.utc(2026, 9, 15, 18, 20),
              amount: 50,
            ),
            ElectricityPaymentTrendPoint(
              campusTime: DateTime.utc(2026, 10, 1, 12),
              amount: 80,
            ),
          ],
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('缴费金额走势'), findsOneWidget);
    expect(find.text('3 条成功记录'), findsOneWidget);
    expect(find.text('¥30.00'), findsOneWidget);
    expect(find.text('¥80.00'), findsOneWidget);
    expect(
      find.byKey(const ValueKey('electricity-payment-trend-plot')),
      findsOneWidget,
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('trend fits a narrow screen with larger text', (tester) async {
    await tester.binding.setSurfaceSize(const Size(360, 800));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(
      _host(
        ElectricityPaymentTrend(
          points: [
            ElectricityPaymentTrendPoint(
              campusTime: DateTime.utc(2026, 8, 30, 9, 10),
              amount: 30,
            ),
            ElectricityPaymentTrendPoint(
              campusTime: DateTime.utc(2026, 9, 15, 18, 20),
              amount: 50,
            ),
          ],
        ),
        textScale: 1.5,
      ),
    );
    await tester.pumpAndSettle();

    expect(
      find.byKey(const ValueKey('electricity-payment-trend-plot')),
      findsOneWidget,
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('trend stays hidden until two valid records are available', (
    tester,
  ) async {
    await tester.pumpWidget(
      _host(
        ElectricityPaymentTrend(
          points: [
            ElectricityPaymentTrendPoint(
              campusTime: DateTime.utc(2026, 9, 15, 18, 20),
              amount: 50,
            ),
          ],
        ),
      ),
    );

    expect(find.text('缴费金额走势'), findsNothing);
    expect(
      find.byKey(const ValueKey('electricity-payment-trend-plot')),
      findsNothing,
    );
  });
}
