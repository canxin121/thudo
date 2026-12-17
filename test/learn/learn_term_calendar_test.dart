import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:forui/forui.dart';
import 'package:material_ui/material_ui.dart';
import 'package:thukit/learn.dart' as sdk;
import 'package:thukit/read.dart' as provenance;
import 'package:thukit/registrar_calendar.dart' as calendar_sdk;

import 'package:thudo/app.dart';
import 'package:thudo/core/core.dart';
import 'package:thudo/data/thukit_registrar_read.dart';
import 'package:thudo/features/learn_calendar/learn_term_calendar_dialog.dart';
import 'package:thudo/state/thukit_learn_controller.dart';
import 'package:thudo/state/thukit_registrar_controller.dart';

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

class _FakeRegistrarRead implements ThuKitRegistrarRead {
  var reads = 0;
  var fail = false;

  @override
  Future<provenance.ReadResult<calendar_sdk.LearnTermCalendar>>
  learnTerms() async {
    reads++;
    if (fail) {
      throw StateError('simulated learn term calendar failure');
    }
    return provenance.ReadResult<calendar_sdk.LearnTermCalendar>(
      data: calendar_sdk.LearnTermCalendar(
        current: const calendar_sdk.AcademicTerm(
          label: '秋季学期',
          startsOn: '2026-09-02',
          endsOn: '2027-01-15',
          teachingWeekOne: '2026-08-31',
          weekCount: 20,
        ),
        upcoming: const [
          calendar_sdk.AcademicTerm(
            label: '春季学期',
            startsOn: '2027-02-21',
            endsOn: '2027-07-02',
            teachingWeekOne: '2027-02-22',
            weekCount: 19,
          ),
        ],
      ),
      metadata: provenance.ReadMetadata(
        source: provenance.ReadSource.live,
        freshness: provenance.CacheFreshness.fresh,
        observedAt: DateTime.utc(2026, 9, 24),
        coverage: provenance.ReadCoverage.complete,
      ),
    );
  }

  @override
  dynamic noSuchMethod(Invocation invocation) =>
      throw UnimplementedError(invocation.memberName.toString());
}

Widget _host(
  _FakeRegistrarRead read, {
  ThuKitLearnActions? learnActions,
  Future<String?> Function(String suggestedName)? savePathPicker,
}) => ProviderScope(
  overrides: [thuKitRegistrarReadProvider.overrideWith((ref) async => read)],
  child: MaterialApp(
    theme: ThudoTheme.light(),
    home: FTheme(
      data: FTheme.neutral.light.desktop,
      platform: .macOS,
      child: Scaffold(
        body: LearnTermCalendarDialog(
          learnActions: learnActions,
          savePathPicker: savePathPicker,
        ),
      ),
    ),
  ),
);

void main() {
  testWidgets('Learn term timeline renders verified SDK response and retries', (
    tester,
  ) async {
    final read = _FakeRegistrarRead();
    await tester.pumpWidget(_host(read));
    await tester.pumpAndSettle();
    expect(find.text('秋季学期'), findsOneWidget);
    expect(find.text('春季学期'), findsOneWidget);
    expect(find.text('教学周起点：2026-08-31 · 共 20 周'), findsOneWidget);
    expect(read.reads, 1);
    expect(
      serviceActionRouteFor('learn', 'read_term_calendar'),
      CampusServiceActionRoute.learnCalendar,
    );
    expect(
      serviceActionRouteFor('info', 'read_term_calendar'),
      CampusServiceActionRoute.unsupported,
    );

    read.fail = true;
    await tester.tap(find.byIcon(Icons.refresh));
    await tester.pumpAndSettle();
    expect(find.textContaining('网络学堂学期日历读取失败，请检查会话后重试'), findsOneWidget);
    expect(read.reads, 2);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Learn term timeline exports and copies .ics via buildIcsCalendar', (
    tester,
  ) async {
    final read = _FakeRegistrarRead();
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
      _host(read, learnActions: actions, savePathPicker: (_) async => outPath),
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
