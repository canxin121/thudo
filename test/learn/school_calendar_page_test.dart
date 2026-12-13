import 'dart:io';
import 'dart:typed_data';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:thudo/data/campus_runtime.dart';
import 'package:thudo/features/school_calendar/school_calendar_page.dart';
import 'package:thudo/features/services/widgets/service_feature_frame.dart';

class _Read {
  const _Read(this.year, this.semester, this.language);
  final int? year;
  final String semester;
  final String language;
}

class _CalendarGateway implements SchoolCalendarRuntimeGateway {
  _CalendarGateway(this.jpeg);

  final Uint8List jpeg;
  final reads = <_Read>[];
  bool fail = false;

  @override
  Future<SchoolCalendar> loadSchoolCalendar({
    int? year,
    required String semester,
    required String language,
  }) async {
    reads.add(_Read(year, semester, language));
    if (fail) throw StateError('simulated school calendar failure');
    return SchoolCalendar(
      latestYear: 2026,
      year: year ?? 2026,
      semester: semester,
      language: language,
      imageBytes: jpeg,
      generatedAt: '2026-09-24T00:00:00Z',
      source: 'live',
      status: 'ready',
    );
  }
}

void main() {
  testWidgets('school calendar uses Rust image and bounded user selections', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1200, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final jpeg = Uint8List.fromList(
      File('test/fixtures/school_calendar.jpg').readAsBytesSync(),
    );
    final gateway = _CalendarGateway(jpeg);
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: ServicePageScope(child: SchoolCalendarPage(gateway: gateway)),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('2026 学年'), findsOneWidget);
    expect(find.byType(Image), findsOneWidget);
    expect(find.byKey(const ValueKey<String>('school-calendar-reset-zoom')), findsOneWidget);
    expect(gateway.reads.length, 1);
    expect(gateway.reads.first.year, isNull);
    expect(gateway.reads.first.semester, 'autumn');

    await tester.tap(
      find.byKey(const ValueKey<String>('school-calendar-year-dropdown')),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('2025 学年').last);
    await tester.pumpAndSettle();
    expect(find.text('2025 学年'), findsOneWidget);
    expect(gateway.reads.last.year, 2025);

    await tester.tap(find.text('秋季'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('春季').last);
    await tester.pumpAndSettle();
    expect(gateway.reads.last.semester, 'spring');

    gateway.fail = true;
    await tester.tap(find.byTooltip('刷新校历'));
    await tester.pumpAndSettle();
    expect(find.textContaining('simulated school calendar failure'), findsOneWidget);
    expect(find.byType(Image), findsNothing);
  });
}
