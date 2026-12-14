import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:forui/forui.dart';
import 'package:thudo/app.dart';
import 'package:thudo/data/experience_preferences.dart';
import 'package:thudo/features/auth/account_management_panel.dart';
import 'package:thudo/features/auth/login_page.dart';
import 'package:thudo/features/overview/overview_data.dart';
import 'package:thudo/features/overview/overview_page.dart';
import 'package:thudo/features/overview/overview_theme.dart';
import 'package:thudo/state/campus_auth_controller.dart';

import '../services/account_management_test.dart' show AccountFixture, identity;
import '../support/inspection_rendering.dart';

double contrast(Color a, Color b) {
  final x = a.computeLuminance(), y = b.computeLuminance();
  return ((x > y ? x : y) + .05) / ((x > y ? y : x) + .05);
}

void main() {
  testWidgets(
    'system theme switches Material Forui overview and account settings together',
    (tester) async {
      await loadInspectionFonts(tester);
      const widgetChannel = MethodChannel('widgets_kit/updates');
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(widgetChannel, (_) async => null);
      addTearDown(
        () => TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
            .setMockMethodCallHandler(widgetChannel, null),
      );
      await tester.binding.setSurfaceSize(const Size(1180, 840));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      addTearDown(
        tester.binding.platformDispatcher.clearPlatformBrightnessTestValue,
      );
      final runtime = AccountFixture()..campus = identity('signed_out');
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            campusRuntimeProvider.overrideWith((ref) async => runtime),
          ],
          child: const ThudoApp(),
        ),
      );
      await tester.pumpAndSettle();
      final repaint = GlobalKey();
      Navigator.of(tester.element(find.byType(LoginPage))).push<void>(
        MaterialPageRoute<void>(
          builder: (_) => RepaintBoundary(
            key: repaint,
            child: OverviewPage(
              data: const OverviewData(
                source: OverviewSource.live,
                greeting: '你好，示例同学',
                semesterLabel: '示例学期',
              ),
              preferences: const DashboardPreferences(
                autoRefresh: false,
                preload: false,
              ),
              accountManagement: AccountManagementPanel(
                onIdentityLogin: () {},
                onSelfServiceLogin: () async {},
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      for (final brightness in [
        Brightness.dark,
        Brightness.light,
        Brightness.dark,
      ]) {
        tester.binding.platformDispatcher.platformBrightnessTestValue =
            brightness;
        await tester.pumpAndSettle();
        final context = tester.element(find.byType(OverviewPage));
        final material = Theme.of(context).colorScheme;
        final forui = FTheme.of(context).colors;
        final colors = ThudoColors.of(context);
        expect(material.brightness, brightness);
        expect(forui.brightness, brightness);
        expect(forui.foreground, material.onSurface);
        expect(forui.primaryForeground, material.onPrimary);
        expect(contrast(colors.ink, colors.background), greaterThan(7));
        expect(contrast(colors.muted, colors.surface), greaterThan(4.5));
        expect(
          contrast(forui.primaryForeground, forui.primary),
          greaterThan(4.5),
        );
        expect(tester.takeException(), isNull);
      }
      await captureInspection(tester, repaint, 'repaired-dark-overview');
      await tester.tap(find.text('设置').last);
      await tester.pumpAndSettle();
      expect(find.text('校园账号 · 一站式'), findsOneWidget);
      expect(find.text('网络自助账号'), findsOneWidget);
      expect(find.text('退出登录'), findsNothing);
      await captureInspection(tester, repaint, 'repaired-dark-settings');
      await tester.binding.setSurfaceSize(const Size(360, 800));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      await captureInspection(tester, repaint, 'repaired-dark-settings-mobile');
      await tester.pumpWidget(const SizedBox());
      await tester.pumpAndSettle();
    },
  );
}
