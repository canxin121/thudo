import 'dart:io';
import 'dart:ui' as ui;
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:forui/forui.dart';
import 'package:thudo/app.dart';
import 'package:thudo/core/core.dart';
import 'package:thudo/features/overview/widgets/overview_navigation.dart';
import 'package:thudo/features/schedule/semester_schedule_page.dart';
import 'package:thudo/features/services/service_workspace_page.dart';
import 'package:thudo/state/campus_auth_controller.dart';
import '../functional_pages/functional_pages_test.dart' as fixtures;
import '../support/inspection_rendering.dart';
import 'schedule_time_edges_test.dart' as schedule;

void main() {
  testWidgets(
    'experience clean workspace real course and UTC schedule pages fit desktop and mobile',
    (tester) async {
      var hasFont = false;
      await tester.runAsync(() async {
        for (final path in [
          '/System/Library/Fonts/PingFang.ttc',
          '/System/Library/Fonts/Supplemental/Songti.ttc',
        ]) {
          final file = File(path);
          if (!await file.exists()) continue;
          await ui.loadFontFromList(
            await file.readAsBytes(),
            fontFamily: 'ExperienceInspection',
          );
          hasFont = true;
          break;
        }
      });
      final gateway = fixtures.FixtureGateway('learn')..richData = true;
      final key = GlobalKey();
      await tester.binding.setSurfaceSize(const Size(1280, 900));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      const widgetChannel = MethodChannel('widgets_kit/updates');
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(widgetChannel, (_) async => null);
      addTearDown(
        () => TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
            .setMockMethodCallHandler(widgetChannel, null),
      );
      await tester.pumpWidget(
        RepaintBoundary(
          key: key,
          child: ProviderScope(
            overrides: [
              campusRuntimeProvider.overrideWith((ref) async => gateway),
            ],
            child: const ThudoApp(),
          ),
        ),
      );
      await tester.pumpAndSettle();
      tester
          .widget<OverviewSidebar>(find.byType(OverviewSidebar))
          .onSelected(2);
      await tester.pumpAndSettle();
      expect(find.byType(ServiceWorkspacePage), findsOneWidget);
      expect(find.text('网络学堂'), findsWidgets);
      expect(find.text('荷塘雨课堂'), findsOneWidget);
      expect(find.byKey(const ValueKey('workspace-connect')), findsNothing);
      expect(tester.takeException(), isNull);
      await captureInspection(tester, key, 'clean-courses-desktop');
      await tester.binding.setSurfaceSize(const Size(390, 844));
      await tester.pumpAndSettle();
      expect(find.text('网络学堂'), findsWidgets);
      expect(tester.takeException(), isNull);
      await captureInspection(tester, key, 'clean-courses-mobile');
      await tester.pumpWidget(const SizedBox());

      var theme = ThudoTheme.light();
      if (hasFont) {
        theme = theme.copyWith(
          textTheme: theme.textTheme.apply(fontFamily: 'ExperienceInspection'),
        );
      }
      await tester.pumpWidget(
        RepaintBoundary(
          key: key,
          child: MaterialApp(
            theme: theme,
            home: FTheme(
              data: FTheme.neutral.light.desktop,
              platform: .macOS,
              child: Scaffold(
                body: SemesterSchedulePage(gateway: schedule.Gateway()),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('UTC 合成课程'), findsOneWidget);
      expect(tester.takeException(), isNull);
      await captureInspection(tester, key, 'corrected-schedule-mobile');
      await tester.pumpWidget(const SizedBox());
    },
  );
}
