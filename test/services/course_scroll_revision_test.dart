import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shuimuli/app.dart';
import 'package:shuimuli/data/campus_runtime.dart';
import 'package:shuimuli/features/overview/widgets/overview_navigation.dart';
import 'package:shuimuli/features/services/widgets/service_feature_frame.dart';
import 'package:shuimuli/state/campus_auth_controller.dart';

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
final _lastCard = find.byKey(const ValueKey('course-card-scroll-c9'));

ScrollableState _scrollState(WidgetTester tester) => tester.state(
  find.descendant(of: _courseScroll, matching: find.byType(Scrollable)),
);

Future<_NineCourses> _openCourses(WidgetTester tester) async {
  final gateway = _NineCourses();
  await tester.binding.setSurfaceSize(const Size(790, 600));
  await tester.pumpWidget(
    ProviderScope(
      overrides: [campusRuntimeProvider.overrideWith((ref) async => gateway)],
      child: const ShuimuliApp(),
    ),
  );
  await tester.pumpAndSettle();
  await tester.tap(
    find.descendant(
      of: find.byType(OverviewBottomNavigation),
      matching: find.text('课程'),
    ),
  );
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
            matching: find.widgetWithText(TextButton, label),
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
        const Size(1280, 500),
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

      await tester.binding.setSurfaceSize(const Size(390, 700));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('course-search')));
      tester.view.viewInsets = FakeViewPadding(
        bottom: 240 * tester.view.devicePixelRatio,
      );
      await tester.pumpAndSettle();
      originalScroll.position.jumpTo(originalScroll.position.maxScrollExtent);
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
