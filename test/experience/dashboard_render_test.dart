import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:forui/forui.dart';
import 'package:thyou/core/core.dart';
import 'package:thyou/data/campus_clock.dart';
import 'package:thyou/data/experience_preferences.dart';
import 'package:thyou/data/service_catalog_repository.dart';
import 'package:thyou/features/overview/overview_data.dart';
import 'package:thyou/features/overview/overview_page.dart';
import 'package:thyou/features/services/service_models.dart';

/// Synthetic, account-free rendering. Screenshots stay in ignored local output;
/// no system font file or real account data is copied into the repository.
class RenderCatalog extends ServiceCatalogRepository {
  RenderCatalog() : super(loadBridgeCatalog: () async => null);
  @override
  Future<List<ServiceItem>> load() async => const [
    ServiceItem(
      id: 'learn',
      title: '网络学堂',
      category: ServiceCategory.academics,
      icon: ServiceIcon.grade,
      status: ServiceStatus.available,
      capabilities: ['read_courses'],
    ),
    ServiceItem(
      id: 'campus_card',
      title: '校园卡',
      category: ServiceCategory.life,
      icon: ServiceIcon.campusCard,
      status: ServiceStatus.available,
      capabilities: ['read_card_balance'],
    ),
    ServiceItem(
      id: 'electricity',
      title: '宿舍电费',
      category: ServiceCategory.life,
      icon: ServiceIcon.generic,
      status: ServiceStatus.available,
      capabilities: ['read_electricity_remainder'],
    ),
  ];
}

Future<void> capture(WidgetTester tester, GlobalKey key, String name) async {
  await tester.runAsync(() async {
    final boundary =
        key.currentContext!.findRenderObject()! as RenderRepaintBoundary;
    final image = await boundary.toImage(pixelRatio: 1);
    try {
      final data = (await image.toByteData(format: ui.ImageByteFormat.png))!;
      final file = File('.local/experience-regression/screenshots/$name.png');
      await file.parent.create(recursive: true);
      await file.writeAsBytes(
        data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes),
      );
    } finally {
      image.dispose();
    }
  });
}

void main() {
  testWidgets(
    'experience synthetic dashboard renders desktop and mobile with loaded service summaries',
    (tester) async {
      var loadedFont = false;
      await tester.runAsync(() async {
        for (final path in [
          '/System/Library/Fonts/PingFang.ttc',
          '/System/Library/Fonts/Supplemental/Songti.ttc',
          '/System/Library/Fonts/STHeiti Light.ttc',
        ]) {
          final file = File(path);
          if (!await file.exists()) continue;
          await ui.loadFontFromList(
            await file.readAsBytes(),
            fontFamily: 'ExperienceInspection',
          );
          loadedFont = true;
          break;
        }
      });
      final now = DateTime.now();
      final overview = OverviewData(
        source: OverviewSource.live,
        date: campusDate(now),
        generatedAt: now,
        greeting: '你好，演示同学',
        semesterLabel: '示例 · 秋季学期',
        pendingTodoCount: 3,
        nextSchedule: const Course(
          startTime: '14:00',
          endTime: '15:35',
          title: '线性代数',
          location: '示例教室',
          accent: Colors.blue,
        ),
        courses: const [
          Course(
            startTime: '14:00',
            endTime: '15:35',
            title: '线性代数',
            location: '示例教室',
            accent: Colors.blue,
          ),
          Course(
            startTime: '16:00',
            endTime: '17:35',
            title: '程序设计',
            location: '示例机房',
            accent: Colors.teal,
          ),
        ],
        todos: const [
          TodoItem(title: '完成课程练习', dueLabel: '今天 23:59'),
          TodoItem(title: '阅读实验说明', dueLabel: '明天 18:00'),
        ],
      );
      final catalog = RenderCatalog();
      final key = GlobalKey();
      final theme = ThyouTheme.light();
      final adaptedTheme = loadedFont
          ? theme.copyWith(
              textTheme: theme.textTheme.apply(
                fontFamily: 'ExperienceInspection',
              ),
            )
          : theme;
      Future<ServiceGlanceData> preview(String id) async => ServiceGlanceData(
        headline: switch (id) {
          'learn' => '4 门课程',
          'campus_card' => '¥36.80',
          _ => '52.6',
        },
        detail: switch (id) {
          'learn' => '线性代数 · 程序设计',
          'campus_card' => '校园卡余额',
          _ => '宿舍电费余额',
        },
        source: 'cache',
        status: 'ready',
        generatedAt: now.toUtc().toIso8601String(),
      );

      addTearDown(() => tester.binding.setSurfaceSize(null));
      await tester.binding.setSurfaceSize(const Size(1280, 1000));
      await tester.pumpWidget(
        RepaintBoundary(
          key: key,
          child: MaterialApp(
            theme: adaptedTheme,
            home: FTheme(
              data: FTheme.neutral.light.desktop,
              platform: .macOS,
              child: OverviewPage(
                data: overview,
                serviceCatalogRepository: catalog,
                preferences: const DashboardPreferences(
                  pinnedServices: ['learn', 'campus_card', 'electricity'],
                ),
                onLoadServiceGlance: preview,
                onSavePreferences: (_) async {},
                onRetry: () {},
              ),
            ),
          ),
        ),
      );
      await tester.pump();
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));
      expect(find.text('¥36.80'), findsOneWidget);
      expect(find.text('4 门课程'), findsOneWidget);
      expect(find.text('52.6'), findsOneWidget);
      expect(tester.takeException(), isNull);
      await capture(tester, key, 'overview-desktop');

      await tester.binding.setSurfaceSize(const Size(390, 844));
      await tester.pump(const Duration(milliseconds: 500));
      expect(tester.takeException(), isNull);
      await capture(tester, key, 'overview-mobile');
      await tester.ensureVisible(find.text('¥36.80'));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      await capture(tester, key, 'overview-mobile-services');
      await tester.pumpWidget(const SizedBox());
    },
  );
}
