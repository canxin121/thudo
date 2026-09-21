import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:thyou/core/core.dart';
import 'package:thyou/data/campus_runtime.dart';
import 'package:thyou/features/schedule/semester_schedule_page.dart';
import 'package:thyou/src/rust/api/campus.dart' as campus_api;

void main() {
  testWidgets('loads the semester once and changes weeks locally', (
    tester,
  ) async {
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.binding.setSurfaceSize(const Size(1200, 900));

    final gateway = _FakeSemesterScheduleGateway(_pageReport());
    await tester.pumpWidget(_host(SemesterSchedulePage(gateway: gateway)));
    await tester.pumpAndSettle();

    expect(gateway.calls, 1);
    expect(find.textContaining('研究生'), findsOneWidget);
    expect(find.text('学期课表'), findsNothing);
    expect(find.text('数据库原理'), findsOneWidget);
    expect(find.text('一教 101'), findsOneWidget);
    expect(find.byKey(const ValueKey('schedule-week-strip')), findsNothing);
    expect(find.text('快速切换'), findsNothing);
    expect(find.text('实时已确认'), findsNothing);
    expect(find.textContaining('已验证的课表缓存'), findsNothing);

    await tester.tap(find.byTooltip('下一周'));
    await tester.pumpAndSettle();

    expect(gateway.calls, 1);
    expect(find.text('高级数据库'), findsOneWidget);
    expect(find.text('三教 204'), findsOneWidget);
  });

  testWidgets('does not render the cache status banner', (tester) async {
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.binding.setSurfaceSize(const Size(1200, 900));

    final gateway = _FakeSemesterScheduleGateway(
      _pageReport(
        source: 'cache',
        status: 'stale',
        error: '当前显示的是已验证的课表缓存，刷新成功后会更新为实时数据。',
      ),
    );
    await tester.pumpWidget(_host(SemesterSchedulePage(gateway: gateway)));
    await tester.pumpAndSettle();

    expect(find.text('数据库原理'), findsOneWidget);
    expect(find.textContaining('已验证的课表缓存'), findsNothing);
  });

  testWidgets('renders a complete schedule board preview', (tester) async {
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.binding.setSurfaceSize(const Size(1280, 900));
    await tester.runAsync(() async {
      final fontBytes = await File(
        '/System/Library/Fonts/STHeiti Light.ttc',
      ).readAsBytes();
      final materialIcons = await File(
        '/opt/homebrew/share/flutter/bin/cache/artifacts/material_fonts/MaterialIcons-Regular.otf',
      ).readAsBytes();
      final iconFont = FontLoader('MaterialIcons')
        ..addFont(Future.value(ByteData.sublistView(materialIcons)));
      await iconFont.load();
      for (final family in [
        'Ahem',
        'Roboto',
        'SF Pro Display',
        'PingFang SC',
      ]) {
        final font = FontLoader(family)
          ..addFont(Future.value(ByteData.sublistView(fontBytes)));
        await font.load();
      }
    });
    final previewKey = GlobalKey();
    await tester.pumpWidget(
      _host(
        RepaintBoundary(
          key: previewKey,
          child: SemesterSchedulePage(
            gateway: _FakeSemesterScheduleGateway(_previewReport()),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    final boundary =
        previewKey.currentContext!.findRenderObject()! as RenderRepaintBoundary;
    await tester.runAsync(() async {
      final image = await boundary.toImage(pixelRatio: 1);
      final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
      final directory = Directory('.local/flutter-schedule-previews')
        ..createSync(recursive: true);
      File(
        '${directory.path}/semester-schedule-desktop.png',
      ).writeAsBytesSync(bytes!.buffer.asUint8List());
      image.dispose();
    });

    await tester.binding.setSurfaceSize(const Size(390, 844));
    await tester.pumpAndSettle();
    final phoneBoundary =
        previewKey.currentContext!.findRenderObject()! as RenderRepaintBoundary;
    await tester.runAsync(() async {
      final image = await phoneBoundary.toImage(pixelRatio: 1);
      final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
      final directory = Directory('.local/flutter-schedule-previews')
        ..createSync(recursive: true);
      File(
        '${directory.path}/semester-schedule-phone.png',
      ).writeAsBytesSync(bytes!.buffer.asUint8List());
      image.dispose();
    });
    expect(find.text('数据库原理'), findsOneWidget);
    expect(find.text('项目讨论'), findsOneWidget);
    expect(find.text('全天通知'), findsOneWidget);
    expect(find.text('周日'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('keeps the seven-day board readable on a phone', (tester) async {
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.binding.setSurfaceSize(const Size(390, 844));
    final gateway = _FakeSemesterScheduleGateway(_previewReport());
    await tester.pumpWidget(_host(SemesterSchedulePage(gateway: gateway)));
    await tester.pumpAndSettle();

    final horizontal = find.byKey(
      const ValueKey('schedule-grid-horizontal-scroll'),
    );
    expect(horizontal, findsOneWidget);
    expect(
      tester.widget<SingleChildScrollView>(horizontal).scrollDirection,
      Axis.horizontal,
    );
    expect(find.text('周一'), findsOneWidget);
    expect(find.text('周日'), findsOneWidget);
    expect(gateway.calls, 1);
    expect(tester.takeException(), isNull);
  });

  testWidgets('removes the blue week chooser without losing week selection', (
    tester,
  ) async {
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.binding.setSurfaceSize(const Size(390, 844));
    final gateway = _FakeSemesterScheduleGateway(_pageReport());
    await tester.pumpWidget(_host(SemesterSchedulePage(gateway: gateway)));
    await tester.pumpAndSettle();

    expect(find.widgetWithText(FilledButton, '第 1 周'), findsNothing);
    expect(find.byKey(const ValueKey('schedule-week-strip')), findsNothing);
    expect(find.text('快速切换'), findsNothing);

    await tester.tap(find.byTooltip('下一周'));
    await tester.pumpAndSettle();
    expect(find.text('高级数据库'), findsOneWidget);
    expect(gateway.calls, 1);
    expect(tester.takeException(), isNull);
  });
}

class _FakeSemesterScheduleGateway implements SemesterScheduleRuntimeGateway {
  _FakeSemesterScheduleGateway(this.response);

  final campus_api.CampusSemesterScheduleDto response;
  int calls = 0;

  @override
  Future<campus_api.CampusSemesterScheduleDto> loadSemesterSchedule() async {
    calls++;
    return response;
  }
}

campus_api.CampusSemesterScheduleDto _pageReport({
  String source = 'live',
  String status = 'ready',
  String? error,
}) {
  return campus_api.CampusSemesterScheduleDto(
    semester: '2026-2027-1',
    stage: 'graduate',
    firstDay: '2026-09-14',
    lastDay: '2026-09-27',
    weekCount: 2,
    currentWeek: 1,
    generatedAt: '2026-09-19T00:00:00Z',
    source: source,
    status: status,
    error: error,
    events: [
      _event(
        id: 'course-1',
        title: '数据库原理',
        startsAt: '2026-09-14T08:00:00+08:00',
        endsAt: '2026-09-14T09:35:00+08:00',
        location: '一教 101',
      ),
      _event(
        id: 'course-2',
        title: '高级数据库',
        startsAt: '2026-09-21T13:30:00+08:00',
        endsAt: '2026-09-21T15:20:00+08:00',
        location: '三教 204',
      ),
    ],
  );
}

campus_api.CampusSemesterScheduleDto _previewReport() {
  return campus_api.CampusSemesterScheduleDto(
    semester: '2026-2027-1',
    stage: 'graduate',
    firstDay: '2026-09-14',
    lastDay: '2026-09-27',
    weekCount: 2,
    currentWeek: 1,
    generatedAt: '2026-09-19T00:00:00Z',
    source: 'live',
    status: 'ready',
    events: [
      _event(
        id: 'preview-course-1',
        title: '数据库原理',
        startsAt: '2026-09-14T08:00:00+08:00',
        endsAt: '2026-09-14T09:35:00+08:00',
        location: '一教 101',
      ),
      _event(
        id: 'preview-course-2',
        title: '项目讨论',
        startsAt: '2026-09-15T08:30:00+08:00',
        endsAt: '2026-09-15T10:20:00+08:00',
        location: '线上会议室 / 复杂系统实验室',
      ),
      _event(
        id: 'preview-course-3',
        title: '并行计算专题',
        startsAt: '2026-09-15T09:00:00+08:00',
        endsAt: '2026-09-15T10:50:00+08:00',
        location: '三教 204',
      ),
      campus_api.CampusScheduleDto(
        id: 'preview-all-day',
        title: '全天通知',
        kind: 'event',
        startsAt: '2026-09-16T00:00:00+08:00',
        endsAt: '2026-09-16T23:59:00+08:00',
        allDay: true,
        location: null,
      ),
    ],
  );
}

campus_api.CampusScheduleDto _event({
  required String id,
  required String title,
  required String startsAt,
  required String endsAt,
  required String location,
}) {
  return campus_api.CampusScheduleDto(
    id: id,
    title: title,
    kind: 'course',
    startsAt: startsAt,
    endsAt: endsAt,
    allDay: false,
    location: location,
  );
}

Widget _host(Widget child) {
  return MaterialApp(
    theme: ThyouTheme.light(),
    home: Scaffold(body: child),
  );
}
