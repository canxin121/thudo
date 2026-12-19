import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:forui/forui.dart';
import 'package:thudo/data/campus_clock.dart';
import 'package:thudo/data/experience_preferences.dart';
import 'package:thudo/data/service_catalog_repository.dart';
import 'package:thudo/features/overview/overview_data.dart';
import 'package:thudo/features/overview/overview_page.dart';
import 'package:thudo/features/services/service_models.dart';
import 'package:thudo/features/services/widgets/service_card.dart';

import '../support/inspection_rendering.dart';

/// Synthetic, account-free rendering. Screenshots stay in ignored local output;
/// no system font file or real account data is copied into the repository.
class RenderCatalog extends ServiceCatalogRepository {
  RenderCatalog() : super(loadBridgeCatalog: () async => null);
  int loads = 0;

  @override
  Future<List<ServiceItem>> load() async {
    loads++;
    return const [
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
        id: 'registrar',
        title: '教务系统',
        category: ServiceCategory.administration,
        icon: ServiceIcon.grade,
        status: ServiceStatus.available,
        capabilities: ['read_grades'],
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
}

void main() {
  testWidgets(
    'experience synthetic dashboard renders desktop and mobile with loaded service summaries',
    (tester) async {
      expect(const DashboardPreferences().pinnedServices, [
        'learn',
        'registrar',
        'electricity',
        'campus_card',
        'info',
        'library',
      ]);
      final loadedFont = await loadInspectionFonts(tester);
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
      Future<ServiceGlanceData> preview(String id) async => ServiceGlanceData(
        headline: switch (id) {
          'learn' => '4 门课程',
          'campus_card' => '¥36.80',
          'registrar' || 'grades' => '2 门课程成绩',
          'exams' => '暂无考试安排',
          _ => '¥52.60',
        },
        detail: switch (id) {
          'learn' => '线性代数 · 程序设计',
          'campus_card' => '校园卡余额',
          'registrar' || 'grades' => '本科 · 平均绩点 3.50',
          'exams' => '当前学期暂无考试',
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
            debugShowCheckedModeBanner: false,
            theme: inspectionMaterialTheme(loadedFont),
            home: FTheme(
              data: inspectionForuiTheme(loadedFont),
              platform: .macOS,
              child: OverviewPage(
                data: overview,
                serviceCatalogRepository: catalog,
                preferences: const DashboardPreferences(),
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
      expect(find.text('2 门课程成绩'), findsOneWidget);
      expect(find.text('¥52.60'), findsOneWidget);
      final serviceCards = find.byType(ServiceCard);
      expect(serviceCards, findsNWidgets(4));
      final firstCard = tester.getRect(serviceCards.at(0));
      final secondCard = tester.getRect(serviceCards.at(1));
      final thirdCard = tester.getRect(serviceCards.at(2));
      expect(firstCard.top, secondCard.top);
      expect(secondCard.top, thirdCard.top);
      expect(firstCard.left, lessThan(secondCard.left));
      expect(secondCard.left, lessThan(thirdCard.left));
      expect(tester.takeException(), isNull);
      await captureInspection(tester, key, 'overview-desktop');

      await tester.binding.setSurfaceSize(const Size(390, 844));
      await tester.pump(const Duration(milliseconds: 500));
      expect(tester.takeException(), isNull);
      await captureInspection(tester, key, 'overview-mobile');
      await tester.ensureVisible(find.text('¥36.80'));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      await captureInspection(tester, key, 'overview-mobile-services');

      expect(catalog.loads, 1);
      await tester.tap(find.text('服务').last);
      await tester.pumpAndSettle();
      expect(find.text('校园服务'), findsOneWidget);
      expect(find.byType(ServiceCard), findsNWidgets(5));
      expect(find.text('¥36.80'), findsOneWidget);
      expect(find.text('4 门课程'), findsOneWidget);
      expect(find.text('2 门课程成绩'), findsOneWidget);
      expect(find.text('¥52.60'), findsOneWidget);
      expect(catalog.loads, 1);
      expect(tester.takeException(), isNull);
      await captureInspection(tester, key, 'catalog-mobile');
      await tester.pumpWidget(const SizedBox());
    },
  );
}
