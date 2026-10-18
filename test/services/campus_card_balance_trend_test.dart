import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shuimuli/core/design_system/shuimuli_theme.dart';
import 'package:shuimuli/features/services/widgets/campus_card_balance_trend.dart';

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
  test('ledger timestamps normalize to campus wall time', () {
    final naive = CampusCardBalanceTrendPoint.fromLedger(
      occurredAt: '2026-10-03 09:45:30.12',
      balanceCents: BigInt.from(1200),
    );
    final offset = CampusCardBalanceTrendPoint.fromLedger(
      occurredAt: '2026-10-03T01:45:30Z',
      balanceCents: BigInt.from(1200),
    );
    final legacySlashDate = CampusCardBalanceTrendPoint.fromLedger(
      occurredAt: '2026/9/15 18:20:00',
      balanceCents: BigInt.from(1200),
    );

    expect(naive?.campusTime, DateTime.utc(2026, 10, 3, 9, 45, 30, 120));
    expect(offset?.campusTime, DateTime.utc(2026, 10, 3, 9, 45, 30));
    expect(legacySlashDate?.campusTime, DateTime.utc(2026, 9, 15, 18, 20));
    expect(
      CampusCardBalanceTrendPoint.fromLedger(
        occurredAt: '2026-02-30 09:45:30',
        balanceCents: BigInt.from(1200),
      ),
      isNull,
    );
  });

  testWidgets('balance trend labels exact min and max from returned rows', (
    tester,
  ) async {
    await tester.pumpWidget(
      _host(
        CampusCardBalanceTrend(
          points: [
            CampusCardBalanceTrendPoint(
              campusTime: DateTime.utc(2026, 10, 3, 8),
              balanceCents: BigInt.from(12500),
            ),
            CampusCardBalanceTrendPoint(
              campusTime: DateTime.utc(2026, 10, 3, 9),
              balanceCents: BigInt.from(8400),
            ),
            CampusCardBalanceTrendPoint(
              campusTime: DateTime.utc(2026, 10, 3, 10),
              balanceCents: BigInt.from(15225),
            ),
          ],
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('余额走势'), findsOneWidget);
    expect(find.text('最低'), findsOneWidget);
    expect(find.text('¥84.00'), findsOneWidget);
    expect(find.text('最高'), findsOneWidget);
    expect(find.text('¥152.25'), findsOneWidget);
    expect(find.text('3 个余额点'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('balance trend fits a narrow screen with larger text', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(360, 800));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(
      _host(
        CampusCardBalanceTrend(
          points: [
            CampusCardBalanceTrendPoint(
              campusTime: DateTime.utc(2026, 10, 3, 8),
              balanceCents: BigInt.from(123456),
            ),
            CampusCardBalanceTrendPoint(
              campusTime: DateTime.utc(2026, 10, 3, 9),
              balanceCents: BigInt.from(124456),
            ),
          ],
        ),
        textScale: 1.5,
      ),
    );
    await tester.pumpAndSettle();

    expect(
      find.byKey(const ValueKey('campus-card-balance-trend-plot')),
      findsOneWidget,
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('trend hides when fewer than two balance records are available', (
    tester,
  ) async {
    await tester.pumpWidget(
      _host(
        CampusCardBalanceTrend(
          points: [
            CampusCardBalanceTrendPoint(
              campusTime: DateTime.utc(2026, 10, 3, 8),
              balanceCents: BigInt.from(1200),
            ),
          ],
        ),
      ),
    );

    expect(find.text('余额走势'), findsNothing);
    expect(
      find.byKey(const ValueKey('campus-card-balance-trend-plot')),
      findsNothing,
    );
  });
}
