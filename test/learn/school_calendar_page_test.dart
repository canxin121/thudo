import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:thukit/info_portal.dart';
import 'package:thukit/read.dart' as provenance;
import 'package:thukit/registrar_calendar.dart' as calendar_sdk;

import 'package:thudo/data/thukit_registrar_read.dart';
import 'package:thudo/features/school_calendar/school_calendar_page.dart';
import 'package:thudo/features/services/widgets/service_feature_frame.dart';
import 'package:thudo/state/thukit_registrar_controller.dart';

class _Read {
  const _Read(this.year, this.semester, this.language);
  final int? year;
  final calendar_sdk.SchoolCalendarSemester semester;
  final calendar_sdk.SchoolCalendarLanguage language;
}

class _FakeRegistrarRead implements ThuKitRegistrarRead {
  _FakeRegistrarRead(this.jpeg);

  final Uint8List jpeg;
  final reads = <_Read>[];
  bool fail = false;

  @override
  Future<provenance.ReadResult<calendar_sdk.SchoolCalendarImage>>
  schoolCalendarImage({
    int? year,
    required calendar_sdk.SchoolCalendarSemester semester,
    required calendar_sdk.SchoolCalendarLanguage language,
  }) async {
    reads.add(_Read(year, semester, language));
    if (fail) throw StateError('simulated school calendar failure');
    return provenance.ReadResult<calendar_sdk.SchoolCalendarImage>(
      data: calendar_sdk.SchoolCalendarImage(
        latestYear: 2026,
        year: year ?? 2026,
        semester: semester,
        language: language,
        bytes: jpeg,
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

void main() {
  testWidgets('school calendar uses thukit SDK image and bounded selections', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1200, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final jpeg = Uint8List.fromList(
      File('test/fixtures/school_calendar.jpg').readAsBytesSync(),
    );
    final read = _FakeRegistrarRead(jpeg);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          thuKitRegistrarReadProvider.overrideWith((ref) async => read),
        ],
        child: MaterialApp(
          home: Scaffold(
            body: ServicePageScope(
              child: SchoolCalendarPage(
                officialCalendarLoader: () async => OfficialSchoolCalendarInfo.fromJson(const <String, dynamic>{}),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('2026 学年'), findsOneWidget);
    expect(find.text('具体起止与放假安排以官方校历为准'), findsOneWidget);
    expect(find.text('国庆节'), findsNothing);
    expect(find.byType(Image), findsOneWidget);
    expect(
      find.byKey(const ValueKey<String>('school-calendar-reset-zoom')),
      findsOneWidget,
    );
    expect(read.reads.length, 1);
    expect(read.reads.first.year, isNull);
    expect(read.reads.first.semester, calendar_sdk.SchoolCalendarSemester.autumn);

    await tester.tap(
      find.byKey(const ValueKey<String>('school-calendar-year-dropdown')),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('2025 学年').last);
    await tester.pumpAndSettle();
    expect(find.text('2025 学年'), findsOneWidget);
    expect(read.reads.last.year, 2025);

    await tester.tap(find.text('秋季'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('春季').last);
    await tester.pumpAndSettle();
    expect(read.reads.last.semester, calendar_sdk.SchoolCalendarSemester.spring);

    read.fail = true;
    await tester.tap(find.byTooltip('刷新校历'));
    await tester.pumpAndSettle();
    expect(find.textContaining('教务数据读取失败，请稍后重试'), findsOneWidget);
    expect(find.textContaining('simulated school calendar failure'), findsNothing);
    expect(find.byType(Image), findsNothing);
  });
}
