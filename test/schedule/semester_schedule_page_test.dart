import 'package:thukit/core.dart' as sdk;
import 'dart:async';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:material_ui/material_ui.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:thudo/core/core.dart';
import 'package:thudo/core/logging/logging.dart';
import 'package:thudo/core/service_data_sync.dart';
import 'package:thudo/data/thukit_failure.dart';
import 'package:thudo/features/schedule/semester_schedule_page.dart';
import 'package:thudo/features/services/widgets/service_feature_frame.dart';
import 'package:thudo/data/semester_schedule_repository.dart';

ScrollableState _scheduleScrollable(WidgetTester tester) =>
    tester.state<ScrollableState>(
      find.descendant(
        of: find.byKey(const ValueKey('schedule-grid-vertical-scroll')),
        matching: find.byType(Scrollable),
      ),
    );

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
    expect(
      tester.getSize(find.byKey(const ValueKey('schedule-week-strip'))).height,
      lessThan(80),
    );
    expect(find.text('学期课表'), findsNothing);
    expect(find.text('数据库原理'), findsOneWidget);
    expect(find.text('一教 101'), findsOneWidget);
    expect(find.byKey(const ValueKey('schedule-week-strip')), findsOneWidget);
    expect(find.text('快速切换'), findsNothing);
    expect(find.text('实时已确认'), findsNothing);
    expect(find.textContaining('已验证的课表缓存'), findsNothing);

    await tester.tap(find.byKey(const ValueKey('schedule-week-2')));
    await tester.pumpAndSettle();

    expect(gateway.calls, 1);
    expect(find.text('高级数据库'), findsOneWidget);
    expect(find.text('三教 204'), findsOneWidget);
  });

  testWidgets(
    'notifies ServiceDataSyncBus schedule revision when live report loads',
    (tester) async {
      addTearDown(() => tester.binding.setSurfaceSize(null));
      await tester.binding.setSurfaceSize(const Size(1200, 900));

      final before = ServiceDataSyncBus.instance.revisionOf('schedule');
      final gateway = _FakeSemesterScheduleGateway(_pageReport());
      await tester.pumpWidget(_host(SemesterSchedulePage(gateway: gateway)));
      await tester.pumpAndSettle();

      expect(
        ServiceDataSyncBus.instance.revisionOf('schedule'),
        greaterThan(before),
      );
    },
  );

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

  testWidgets(
    'shows interaction_required guidance and logs structured diagnostic error',
    (tester) async {
      addTearDown(() => tester.binding.setSurfaceSize(null));
      await tester.binding.setSurfaceSize(const Size(1200, 900));
      await AppLogService.instance.clear(clearFiles: false);

      var authActionTapped = false;
      final gateway = _FailingScheduleGateway(
        const ThuKitFailure(
          service: 'registrar',
          code: 'interaction_required',
          diagnosticId: 'diag-sched-2fa',
        ),
      );
      await tester.pumpWidget(
        _host(
          SemesterSchedulePage(
            gateway: gateway,
            onSessionExpired: () => authActionTapped = true,
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('需要完成安全验证'), findsOneWidget);
      expect(find.textContaining('安全验证'), findsAtLeastNWidgets(1));
      expect(find.text('前往验证'), findsOneWidget);

      await tester.tap(find.text('前往验证'));
      await tester.pumpAndSettle();
      expect(authActionTapped, isTrue);

      final logged = AppLogService.instance.filterEntries(
        tag: 'schedule',
        keyword: 'diag-sched-2fa',
      );
      expect(logged, isNotEmpty);
      expect(logged.last.fields['service'], 'registrar');
      expect(logged.last.fields['code'], 'interaction_required');
    },
  );

  testWidgets(
    'falls back to read-only semester schedule on pure workspace service_unavailable and logs warning',
    (tester) async {
      addTearDown(() => tester.binding.setSurfaceSize(null));
      await tester.binding.setSurfaceSize(const Size(1200, 900));
      await AppLogService.instance.clear(clearFiles: false);

      final gateway = _FailingScheduleGateway(
        const ThuKitFailure(
          service: 'registrar',
          code: 'service_unavailable',
          diagnosticId: 'diag-ws-fallback',
        ),
        fallbackSchedule: _pageReport(),
      );
      await tester.pumpWidget(_host(SemesterSchedulePage(gateway: gateway)));
      await tester.pumpAndSettle();

      expect(find.text('数据库原理'), findsOneWidget);
      final warnings = AppLogService.instance.filterEntries(
        tag: 'schedule',
        minLevel: AppLogLevel.warn,
        keyword: 'diag-ws-fallback',
      );
      expect(warnings, isNotEmpty);
    },
  );

  testWidgets('a re-read keeps the verified board instead of the skeleton', (
    tester,
  ) async {
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.binding.setSurfaceSize(const Size(1200, 900));

    final gateway = _DeferredSecondCallGateway(_pageReport());
    await tester.pumpWidget(
      _toolbarHost(SemesterSchedulePage(gateway: gateway)),
    );
    await tester.pumpAndSettle();

    expect(gateway.calls, 1);
    expect(find.text('数据库原理'), findsOneWidget);

    await tester.tap(find.byTooltip('刷新课表'));
    await tester.pump();

    // The Rust read is cache-first, so a refresh must not blank a board the
    // user is already reading.
    expect(find.text('数据库原理'), findsOneWidget);
    expect(find.text('正在更新课表'), findsOneWidget);

    gateway.finishSecond();
    await tester.pumpAndSettle();

    expect(gateway.calls, 2);
    expect(find.text('数据库原理'), findsOneWidget);
    expect(find.text('正在更新课表'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('renders a complete schedule board preview', (tester) async {
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.binding.setSurfaceSize(const Size(1280, 900));
    await tester.runAsync(() async {
      final iconFontFile = File(
        '/opt/homebrew/share/flutter/bin/cache/artifacts/material_fonts/MaterialIcons-Regular.otf',
      );
      if (iconFontFile.existsSync()) {
        final materialIcons = await iconFontFile.readAsBytes();
        final iconFont = FontLoader('MaterialIcons')
          ..addFont(Future.value(ByteData.sublistView(materialIcons)));
        await iconFont.load();
      }
      final cjkFontFile = File('/System/Library/Fonts/STHeiti Light.ttc');
      if (cjkFontFile.existsSync()) {
        final fontBytes = await cjkFontFile.readAsBytes();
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

  testWidgets(
    'seven days and conflicting courses fit without horizontal scrolling',
    (tester) async {
      addTearDown(() => tester.binding.setSurfaceSize(null));
      final gateway = _FakeSemesterScheduleGateway(_previewReport());
      for (final width in [320.0, 390.0, 620.0, 1280.0]) {
        for (final scale in [1.0, 1.8]) {
          await tester.binding.setSurfaceSize(Size(width, 844));
          await tester.pumpWidget(
            MaterialApp(
              theme: ThudoTheme.dark(),
              home: MediaQuery(
                data: MediaQueryData(textScaler: TextScaler.linear(scale)),
                child: Scaffold(body: SemesterSchedulePage(gateway: gateway)),
              ),
            ),
          );
          await tester.pumpAndSettle();
          expect(
            find.byKey(const ValueKey('schedule-grid-horizontal-scroll')),
            findsNothing,
          );
          final monday = tester.getRect(find.text('周一'));
          final sunday = tester.getRect(find.text('周日'));
          expect(monday.left, greaterThanOrEqualTo(0));
          expect(sunday.right, lessThanOrEqualTo(width));
          expect(monday.top, closeTo(sunday.top, 0.01));
          for (final day in ['周一', '周二', '周三', '周四', '周五', '周六', '周日']) {
            expect(find.text(day).hitTestable(), findsOneWidget);
          }
          final first = tester.getRect(
            find.byKey(const ValueKey('schedule-course-preview-course-2-1')),
          );
          final second = tester.getRect(
            find.byKey(const ValueKey('schedule-course-preview-course-3-1')),
          );
          expect(first.right, lessThanOrEqualTo(second.left));
          expect(
            second.right,
            lessThanOrEqualTo(tester.getRect(find.text('周三')).left),
          );
          expect(
            tester.takeException(),
            isNull,
            reason: 'width=$width scale=$scale',
          );
        }
      }
      expect(gateway.calls, 1);
      await tester.tap(find.text('数据库原理'));
      await tester.pumpAndSettle();
      expect(find.text('一教 101'), findsWidgets);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('a normal desktop window shows the whole day without scrolling', (
    tester,
  ) async {
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.binding.setSurfaceSize(const Size(1280, 900));
    await tester.pumpWidget(
      _host(
        SemesterSchedulePage(
          gateway: _FakeSemesterScheduleGateway(_previewReport()),
        ),
      ),
    );
    await tester.pumpAndSettle();

    final scrollable = _scheduleScrollable(tester);
    expect(scrollable.position.axis, Axis.vertical);
    // The whole registrar day is on screen, so nothing is left to scroll and
    // every period row keeps a readable height instead of hiding behind a
    // fixed-size board.
    expect(scrollable.position.maxScrollExtent, 0);
    for (final period in ['1', '7', '14']) {
      expect(find.text(period), findsWidgets, reason: 'period $period');
    }
    expect(tester.takeException(), isNull);
  });

  testWidgets('a short window keeps the vertical scroll', (tester) async {
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.binding.setSurfaceSize(const Size(1280, 420));
    await tester.pumpWidget(
      _host(
        SemesterSchedulePage(
          gateway: _FakeSemesterScheduleGateway(_previewReport()),
        ),
      ),
    );
    await tester.pumpAndSettle();

    final scrollable = _scheduleScrollable(tester);
    expect(scrollable.position.maxScrollExtent, greaterThan(0));
    expect(tester.takeException(), isNull);
  });

  testWidgets('day headers keep the weekday and its date on one line', (
    tester,
  ) async {
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final gateway = _FakeSemesterScheduleGateway(_previewReport());
    // A desktop column has room for the full date; a phone column shows the
    // day of month. Both must sit on the weekday's line, not below it.
    for (final (width, date) in [(1280.0, '9/14'), (390.0, '14')]) {
      await tester.binding.setSurfaceSize(Size(width, 844));
      await tester.pumpWidget(_host(SemesterSchedulePage(gateway: gateway)));
      await tester.pumpAndSettle();

      final weekday = tester.getRect(find.text('周一'));
      final dateRects = [
        for (final element in find.text(date).evaluate())
          MatrixUtils.transformRect(
            element.renderObject!.getTransformTo(null),
            Offset.zero & (element.renderObject! as RenderBox).size,
          ),
      ];
      expect(
        dateRects.any((rect) => (rect.center.dy - weekday.center.dy).abs() < 1),
        isTrue,
        reason:
            'width=$width: the date "$date" should share the weekday line '
            '(weekday center ${weekday.center.dy}, dates ${dateRects.map((r) => r.center.dy).toList()})',
      );
      expect(tester.takeException(), isNull, reason: 'width=$width');
    }
  });

  testWidgets('week thumbnails select the same locally loaded weekly board', (
    tester,
  ) async {
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.binding.setSurfaceSize(const Size(390, 844));
    final gateway = _FakeSemesterScheduleGateway(_pageReport());
    await tester.pumpWidget(_host(SemesterSchedulePage(gateway: gateway)));
    await tester.pumpAndSettle();

    expect(find.widgetWithText(FilledButton, '第 1 周'), findsNothing);
    expect(find.byKey(const ValueKey('schedule-week-strip')), findsOneWidget);
    expect(find.text('快速切换'), findsNothing);

    await tester.tap(find.byTooltip('下一周'));
    await tester.pumpAndSettle();
    expect(find.text('高级数据库'), findsOneWidget);
    expect(gateway.calls, 1);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'top bar omits external calendar links and fits 390px narrow screen cleanly',
    (tester) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);

      final gateway = _FakeSemesterScheduleGateway(_pageReport());
      await tester.pumpWidget(
        _toolbarHost(SemesterSchedulePage(gateway: gateway)),
      );
      await tester.pumpAndSettle();

      // External navigation buttons must not appear in the schedule top bar.
      expect(
        find.byKey(const ValueKey('schedule-school-calendar-btn')),
        findsNothing,
      );
      expect(
        find.byKey(const ValueKey('schedule-term-calendar-btn')),
        findsNothing,
      );
      expect(find.text('校历'), findsNothing);
      expect(find.text('学期'), findsNothing);
      expect(find.byTooltip('学期时间线'), findsNothing);

      // Pure schedule actions remain available and stay inside the 390px bar.
      final switcher = find.byKey(const ValueKey('schedule-semester-switcher'));
      final refresh = find.byTooltip('刷新课表');
      final moreMenu = find.byKey(const ValueKey('schedule-more-menu'));
      expect(switcher, findsOneWidget);
      expect(refresh, findsOneWidget);
      expect(moreMenu, findsOneWidget);

      expect(tester.getRect(switcher).right, lessThanOrEqualTo(390));
      expect(tester.getRect(refresh).right, lessThanOrEqualTo(390));
      expect(tester.getRect(moreMenu).right, lessThanOrEqualTo(390));

      // Secondary schedule action (ICS export) lives in the compact more menu.
      await tester.tap(moreMenu);
      await tester.pumpAndSettle();
      expect(find.text('导出课表 ICS'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'top bar keeps schedule actions on wide screen without external links',
    (tester) async {
      tester.view.physicalSize = const Size(1200, 900);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);

      final gateway = _FakeSemesterScheduleGateway(_pageReport());
      await tester.pumpWidget(
        _toolbarHost(SemesterSchedulePage(gateway: gateway)),
      );
      await tester.pumpAndSettle();

      expect(
        find.byKey(const ValueKey('schedule-school-calendar-btn')),
        findsNothing,
      );
      expect(
        find.byKey(const ValueKey('schedule-term-calendar-btn')),
        findsNothing,
      );
      expect(find.text('校历'), findsNothing);
      expect(
        find.byKey(const ValueKey('schedule-semester-switcher')),
        findsOneWidget,
      );
      expect(find.byTooltip('导出课表 ICS'), findsOneWidget);
      expect(find.byTooltip('刷新课表'), findsOneWidget);
      expect(find.byKey(const ValueKey('schedule-more-menu')), findsNothing);
      expect(tester.takeException(), isNull);
    },
  );
}

/// A second read that stays in flight until the test releases it, so the
/// "already showing a verified board" path can be observed.
class _DeferredSecondCallGateway implements ScheduleWorkspaceGateway {
  _DeferredSecondCallGateway(this.response);

  final SemesterScheduleModel response;
  int calls = 0;
  final Completer<SemesterScheduleModel> _second = Completer();

  @override
  Future<SemesterScheduleModel> loadSemesterSchedule({sdk.ReadPolicy? policy}) {
    calls++;
    if (calls == 1) return Future.value(response);
    return _second.future;
  }

  @override
  Future<ScheduleWorkspace> loadScheduleWorkspace({sdk.ReadPolicy? policy}) =>
      throw UnimplementedError();

  @override
  Future<ScheduleWorkspace> saveScheduleEvent(ScheduleEdit input) =>
      throw UnimplementedError();

  @override
  Future<ScheduleWorkspace> changeScheduleEvent({
    required String eventId,
    required String scope,
    required String action,
  }) => throw UnimplementedError();

  @override
  Future<ScheduleWorkspace> linkScheduleCourse({
    required String eventId,
    String? courseId,
    bool automatic = false,
  }) => throw UnimplementedError();

  void finishSecond() => _second.complete(response);
}

class _FakeSemesterScheduleGateway implements ScheduleWorkspaceGateway {
  _FakeSemesterScheduleGateway(this.response);

  final SemesterScheduleModel response;
  int calls = 0;

  @override
  Future<SemesterScheduleModel> loadSemesterSchedule({sdk.ReadPolicy? policy}) async {
    calls++;
    return response;
  }

  @override
  Future<ScheduleWorkspace> loadScheduleWorkspace({sdk.ReadPolicy? policy}) =>
      throw UnimplementedError();

  @override
  Future<ScheduleWorkspace> saveScheduleEvent(ScheduleEdit input) =>
      throw UnimplementedError();

  @override
  Future<ScheduleWorkspace> changeScheduleEvent({
    required String eventId,
    required String scope,
    required String action,
  }) => throw UnimplementedError();

  @override
  Future<ScheduleWorkspace> linkScheduleCourse({
    required String eventId,
    String? courseId,
    bool automatic = false,
  }) => throw UnimplementedError();
}

SemesterScheduleModel _pageReport({
  String source = 'live',
  String status = 'ready',
  String? error,
}) {
  return SemesterScheduleModel(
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

SemesterScheduleModel _previewReport() {
  return SemesterScheduleModel(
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
      ScheduleEventModel(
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

ScheduleEventModel _event({
  required String id,
  required String title,
  required String startsAt,
  required String endsAt,
  required String location,
}) {
  return ScheduleEventModel(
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
    theme: ThudoTheme.light(),
    home: Scaffold(body: child),
  );
}

/// The per-card refresh button lives in the service toolbar, so a page-level
/// refresh can only be exercised inside a real host.
Widget _toolbarHost(Widget child) {
  return MaterialApp(
    theme: ThudoTheme.light(),
    home: ServicePageHost(child: child),
  );
}

class _FailingScheduleGateway implements ScheduleWorkspaceGateway {
  _FailingScheduleGateway(this.error, {this.fallbackSchedule});

  final Object error;
  final SemesterScheduleModel? fallbackSchedule;

  @override
  Future<ScheduleWorkspace> loadScheduleWorkspace({sdk.ReadPolicy? policy}) async {
    throw error;
  }

  @override
  Future<SemesterScheduleModel> loadSemesterSchedule({
    sdk.ReadPolicy? policy,
  }) async {
    final fallback = fallbackSchedule;
    if (fallback != null) return fallback;
    throw error;
  }

  @override
  Future<ScheduleWorkspace> saveScheduleEvent(ScheduleEdit input) =>
      throw UnimplementedError();

  @override
  Future<ScheduleWorkspace> changeScheduleEvent({
    required String eventId,
    required String scope,
    required String action,
  }) => throw UnimplementedError();

  @override
  Future<ScheduleWorkspace> linkScheduleCourse({
    required String eventId,
    String? courseId,
    bool automatic = false,
  }) => throw UnimplementedError();
}
