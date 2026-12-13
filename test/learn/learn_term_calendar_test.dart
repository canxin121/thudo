import 'dart:io';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:thukit/learn.dart' as sdk;
import 'package:thudo/state/thukit_learn_controller.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:forui/forui.dart';
import 'package:thudo/app.dart';
import 'package:thudo/core/core.dart';
import 'package:thudo/data/campus_runtime.dart';
import 'package:thudo/features/learn_calendar/learn_term_calendar_dialog.dart';


class _FakeLearnActions implements ThuKitLearnActions {
  final List<({String calendarName, List<sdk.LearnIcsEventInput> events})>
  icsCalls = [];

  @override
  Future<String> buildIcsCalendar({
    required String calendarName,
    required List<sdk.LearnIcsEventInput> events,
  }) async {
    icsCalls.add((calendarName: calendarName, events: events));
    return 'BEGIN:VCALENDAR\nVERSION:2.0\nX-WR-CALNAME:$calendarName\nEND:VCALENDAR';
  }

  @override
  dynamic noSuchMethod(Invocation invocation) =>
      throw UnimplementedError(invocation.memberName.toString());
}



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
  theme: ThudoTheme.light(),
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

  testWidgets('Learn term timeline exports and copies .ics via buildIcsCalendar', (
    tester,
  ) async {
    final gateway = _CalendarGateway();
    final actions = _FakeLearnActions();
    final tmpDir = Directory.systemTemp.createTempSync('thudo_ics_test_');
    addTearDown(() => tmpDir.deleteSync(recursive: true));
    final outPath = '${tmpDir.path}/terms.ics';
    String? copiedText;
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      SystemChannels.platform,
      (call) async {
        if (call.method == 'Clipboard.setData') {
          copiedText = (call.arguments as Map)['text'] as String?;
        }
        return null;
      },
    );
    addTearDown(
      () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        SystemChannels.platform,
        null,
      ),
    );

    await tester.pumpWidget(
      MaterialApp(
        theme: ThudoTheme.light(),
        home: FTheme(
          data: FTheme.neutral.light.desktop,
          platform: .macOS,
          child: Scaffold(
            body: LearnTermCalendarDialog(
              gateway: gateway,
              learnActions: actions,
              savePathPicker: (_) async => outPath,
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(
      find.byKey(const ValueKey<String>('learn-calendar-copy-ics-button')),
    );
    await tester.pumpAndSettle();
    expect(actions.icsCalls, hasLength(1));
    expect(actions.icsCalls.first.events, hasLength(2));
    expect(copiedText, contains('BEGIN:VCALENDAR'));

    await tester.tap(
      find.byKey(const ValueKey<String>('learn-calendar-export-ics-button')),
    );
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 100)),
    );
    await tester.pump(const Duration(milliseconds: 250));
    expect(actions.icsCalls, hasLength(2));
    expect(File(outPath).readAsStringSync(), contains('BEGIN:VCALENDAR'));
  });
}
