import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:forui/forui.dart';
import 'package:shuimuli/app.dart';
import 'package:shuimuli/core/core.dart';
import 'package:shuimuli/data/campus_runtime.dart';
import 'package:shuimuli/features/learn_calendar/learn_term_calendar_dialog.dart';

class _CalendarGateway implements LearnCalendarRuntimeGateway {
  var reads = 0;
  var invalid = false;

  @override
  Future<LearnTermCalendar> loadLearnTermCalendar() async {
    reads++;
    return LearnTermCalendar(
      current: const LearnTerm(
        id: '2026-2027-1',
        label: '秋季学期',
        startDate: '2026-09-02',
        endDate: '2027-01-15',
        firstDay: '2026-08-31',
        weekCount: 20,
      ),
      upcoming: const [
        LearnTerm(
          id: '2026-2027-2',
          label: '春季学期',
          startDate: '2027-02-21',
          endDate: '2027-07-02',
          firstDay: '2027-02-22',
          weekCount: 19,
        ),
      ],
      generatedAt: '2026-09-24T00:00:00Z',
      source: invalid ? 'cache' : 'live',
      status: 'ready',
    );
  }
}

Widget _host(_CalendarGateway gateway) => MaterialApp(
  theme: ShuimuliTheme.light(),
  home: FTheme(
    data: FTheme.neutral.light.desktop,
    platform: .macOS,
    child: Scaffold(body: LearnTermCalendarDialog(gateway: gateway)),
  ),
);

void main() {
  testWidgets('Learn term timeline renders only a verified live response', (
    tester,
  ) async {
    final gateway = _CalendarGateway();
    await tester.pumpWidget(_host(gateway));
    await tester.pumpAndSettle();
    expect(find.text('秋季学期'), findsOneWidget);
    expect(find.text('春季学期'), findsOneWidget);
    expect(find.text('教学周起点：2026-08-31 · 共 20 周'), findsOneWidget);
    expect(gateway.reads, 1);
    expect(
      serviceActionRouteFor('learn', 'read_term_calendar'),
      CampusServiceActionRoute.learnCalendar,
    );
    expect(
      serviceActionRouteFor('info', 'read_term_calendar'),
      CampusServiceActionRoute.unsupported,
    );

    gateway.invalid = true;
    await tester.tap(find.byIcon(Icons.refresh));
    await tester.pumpAndSettle();
    expect(find.textContaining('网络学堂学期日历读取失败，请检查会话后重试'), findsOneWidget);
    expect(gateway.reads, 2);
    expect(tester.takeException(), isNull);
  });
}
