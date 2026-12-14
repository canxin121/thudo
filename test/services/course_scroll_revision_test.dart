import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:forui/forui.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:thudo/app.dart';
import 'package:thudo/data/campus_runtime.dart';
import 'package:thudo/features/overview/widgets/overview_navigation.dart';
import 'package:thudo/features/services/widgets/service_feature_frame.dart';
import 'package:thudo/state/campus_auth_controller.dart';

import '../functional_pages/functional_pages_test.dart' show FixtureGateway;
import '../support/inspection_rendering.dart';

class _NineCourses extends FixtureGateway
    implements
        LearnFilesRuntimeGateway,
        LearnHomeworkRuntimeGateway,
        LearnDiscussionsRuntimeGateway {
  _NineCourses() : super('learn');

  @override
  Future<List<LearnCourse>> loadLearnCourses() async {
    hit('courses');
    return [
      for (var i = 1; i <= 9; i++)
        LearnCourse(
          courseId: 'scroll-c$i',
          title: i == 9 ? '三维空间计算基础' : '课程 $i',
          instructor: '任课教师',
          courseCode: '1000000$i',
          semester: '2026-2027-1',
        ),
    ];
  }
}

final _courseScroll = find.byKey(const PageStorageKey('course-grid-scroll'));
final _masterListScroll = find.byKey(
  const PageStorageKey('course-master-list-scroll'),
);
final _lastCard = find.byKey(const ValueKey('course-card-scroll-c9'));
final _lastMasterItem = find.byKey(const ValueKey('course-master-scroll-c9'));

ScrollableState _scrollState(WidgetTester tester, [Finder? scrollFinder]) =>
    tester.state(
      find.descendant(
        of: scrollFinder ?? _courseScroll,
        matching: find.byType(Scrollable),
      ),
    );

Future<_NineCourses> _openCourses(WidgetTester tester) async {

  final gateway = _NineCourses();
  await tester.binding.setSurfaceSize(const Size(790, 600));
  await tester.pumpWidget(
    ProviderScope(
      overrides: [campusRuntimeProvider.overrideWith((ref) async => gateway)],
      child: const ThudoApp(),
    ),
  );
  await tester.pumpAndSettle();
  final bottomNav = find.descendant(
    of: find.byType(OverviewBottomNavigation),
    matching: find.text('课程'),
  );
  final navTarget = bottomNav.evaluate().isNotEmpty
      ? bottomNav
      : find.text('课程').first;
  await tester.tap(navTarget);
  await tester.pumpAndSettle();
  expect(find.text('9/9'), findsOneWidget);
  return gateway;
}

void _expectLastCardVisible(WidgetTester tester) {
  final viewport = tester.getRect(_courseScroll);
  final card = tester.getRect(_lastCard);
  final frame = tester.getRect(find.byType(ServiceFeatureFrame));
  final navigation = find.byType(OverviewBottomNavigation);
  final contentBottom = navigation.evaluate().isEmpty
      ? frame.bottom
      : tester.getRect(navigation).top;
  expect(
    card.bottom,
    lessThanOrEqualTo(contentBottom),
    reason: 'The complete last course must fit above the bottom navigation.',
  );
  expect(viewport.bottom, lessThanOrEqualTo(frame.bottom));
  expect(card.top, greaterThanOrEqualTo(viewport.top));
  expect(card.bottom, lessThanOrEqualTo(viewport.bottom));
  for (final label in ['公告', '资料', '作业', '讨论']) {
    expect(
      find
          .descendant(
            of: _lastCard,
            matching: find.widgetWithText(FButton, label),
          )
          .hitTestable(),
      findsOneWidget,
      reason: 'The final course action $label must be reachable.',
    );
  }
  expect(
    find.ancestor(
      of: _courseScroll,
      matching: find.byWidgetPredicate(
        (widget) =>
            widget is SingleChildScrollView &&
            widget.scrollDirection == Axis.vertical,
      ),
    ),
    findsNothing,
  );
  expect(tester.takeException(), isNull);
}

void main() {
  const widgetsChannel = MethodChannel('widgets_kit/updates');

  setUpAll(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(widgetsChannel, (_) async => null);
  });

  tearDownAll(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(widgetsChannel, null);
  });
  testWidgets(
    'mouse wheel reaches every action of the ninth course in a short embedded page',
    (tester) async {
      addTearDown(() => tester.binding.setSurfaceSize(null));
      await loadInspectionFonts(tester);
      final gateway = await _openCourses(tester);
      final reads = gateway.calls['courses'];
      final scroll = _scrollState(tester);
      final frame = tester.getRect(find.byType(ServiceFeatureFrame));
      final point = tester.getRect(_courseScroll).intersect(frame).center;
      final mouse = TestPointer(1, PointerDeviceKind.mouse);
      await tester.sendEventToBinding(mouse.hover(point));
      await tester.sendEventToBinding(mouse.scroll(const Offset(0, 10000)));
      await tester.pumpAndSettle();
      expect(scroll.position.pixels, scroll.position.maxScrollExtent);
      _expectLastCardVisible(tester);
      expect(gateway.calls['courses'], reads);
    },
  );

  testWidgets(
    'course scroll stays reachable after resizing, touch scrolling and opening the keyboard',
    (tester) async {
      addTearDown(() => tester.binding.setSurfaceSize(null));
      addTearDown(tester.view.resetViewInsets);
      await loadInspectionFonts(tester);
      final gateway = await _openCourses(tester);
      final reads = gateway.calls['courses'];
      final originalScroll = _scrollState(tester);
      for (final size in [
        const Size(790, 800),
        const Size(790, 600),
        const Size(390, 600),
        const Size(320, 480),
      ]) {
        await tester.binding.setSurfaceSize(size);
        await tester.pumpAndSettle();
        expect(_scrollState(tester), same(originalScroll));
        originalScroll.position.jumpTo(0);
        await tester.pumpAndSettle();
        // Use touch gestures on the list itself, without scrolling any outer
        // container on its behalf (ensureVisible would conceal this defect).
        for (var i = 0; i < 30; i++) {
          final position = originalScroll.position;
          if (position.pixels >= position.maxScrollExtent) break;
          final frame = tester.getRect(find.byType(ServiceFeatureFrame));
          final visible = tester.getRect(_courseScroll).intersect(frame);
          await tester.dragFrom(
            Offset(visible.center.dx, visible.bottom - 12),
            Offset(0, -(visible.height - 24)),
          );
          await tester.pumpAndSettle();
        }
        expect(
          originalScroll.position.pixels,
          originalScroll.position.maxScrollExtent,
          reason: 'Touch scrolling at $size must reach the end.',
        );
        _expectLastCardVisible(tester);
        expect(
          find.byKey(const ValueKey('course-search')).hitTestable(),
          findsOneWidget,
        );
        expect(gateway.calls['courses'], reads);
      }

      // At wide desktop width (1280x500), courses switch to Master-Detail layout:
      // verify touch scrolling reaches the ninth course in the master list and
      // selecting it displays its detail tabs without overflow.
      await tester.binding.setSurfaceSize(const Size(1280, 500));
      await tester.pumpAndSettle();
      expect(_masterListScroll, findsOneWidget);
      final masterScroll = _scrollState(tester, _masterListScroll);
      masterScroll.position.jumpTo(0);
      await tester.pumpAndSettle();
      for (var i = 0; i < 30; i++) {
        final position = masterScroll.position;
        if (position.pixels >= position.maxScrollExtent) break;
        final frame = tester.getRect(find.byType(ServiceFeatureFrame));
        final visible = tester.getRect(_masterListScroll).intersect(frame);
        await tester.dragFrom(
          Offset(visible.center.dx, visible.bottom - 12),
          Offset(0, -(visible.height - 24)),
        );
        await tester.pumpAndSettle();
      }
      expect(
        masterScroll.position.pixels,
        masterScroll.position.maxScrollExtent,
        reason: 'Touch scrolling at Size(1280, 500) must reach the end.',
      );
      expect(_lastMasterItem.hitTestable(), findsOneWidget);
      await tester.tap(_lastMasterItem);
      await tester.pumpAndSettle();
      for (final tab in ['homework', 'announcements', 'files', 'discussions']) {
        expect(
          find
              .byKey(ValueKey('course-detail-tab-$tab'))
              .hitTestable(),
          findsOneWidget,
          reason: 'Detail tab $tab must be reachable in Master-Detail mode.',
        );
      }
      expect(
        find.byKey(const ValueKey('course-search')).hitTestable(),
        findsOneWidget,
      );
      expect(gateway.calls['courses'], reads);
      expect(tester.takeException(), isNull);

      await tester.binding.setSurfaceSize(const Size(390, 860));
      await tester.pumpAndSettle();
      final narrowScroll = _scrollState(tester);
      await tester.tap(find.byKey(const ValueKey('course-search')));
      tester.view.viewInsets = FakeViewPadding(
        bottom: 240 * tester.view.devicePixelRatio,
      );
      await tester.pumpAndSettle();
      narrowScroll.position.jumpTo(narrowScroll.position.maxScrollExtent);
      await tester.pumpAndSettle();
      _expectLastCardVisible(tester);
      await tester.enterText(find.byKey(const ValueKey('course-search')), '三维');
      await tester.pumpAndSettle();
      expect(find.text('1/9'), findsOneWidget);
      _expectLastCardVisible(tester);
      expect(gateway.calls['courses'], reads);
    },
  );
}
