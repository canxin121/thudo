import 'package:forui/forui.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:thudo/core/core.dart';
import 'package:thudo/data/experience_preferences.dart';
import 'package:thudo/features/overview/widgets/service_glance_preview.dart';
import 'package:thudo/features/services/service_models.dart';
import 'package:thudo/features/services/widgets/service_card.dart';

void main() {
  testWidgets('design system builds inside a material tree', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: ThudoTheme.light(),
        darkTheme: ThudoTheme.dark(),
        home: const Scaffold(
          body: ThudoContent(
            child: ThudoSurface(child: ThudoSectionHeader(title: 'Overview')),
          ),
        ),
      ),
    );

    expect(find.text('Overview'), findsOneWidget);
    expect(
      ThudoThemeExtension.of(tester.element(find.text('Overview'))).success,
      ThudoColors.light.success,
    );
    expect(ThudoBreakpoints.fromWidth(390), ThudoWindowSize.compact);
    expect(ThudoBreakpoints.fromWidth(1024), ThudoWindowSize.expanded);
  });

  testWidgets(
    'ThudoUniformGrid enforces equal column widths and per-row equal heights',
    (tester) async {
      await tester.binding.setSurfaceSize(const Size(900, 800));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      await tester.pumpWidget(
        MaterialApp(
          theme: ThudoTheme.light(),
          home: Scaffold(
            body: SingleChildScrollView(
              padding: const EdgeInsets.all(16),
              child: ThudoUniformGrid(
                minCardWidth: 240,
                maxColumns: 3,
                gap: 12,
                children: [
                  // Row 1: short + tall + medium (with LayoutBuilder inside)
                  Container(
                    key: const ValueKey('c0'),
                    height: 60,
                    color: Colors.red,
                  ),
                  LayoutBuilder(
                    key: const ValueKey('c1'),
                    builder: (_, _) =>
                        Container(height: 140, color: Colors.green),
                  ),
                  Container(
                    key: const ValueKey('c2'),
                    height: 90,
                    color: Colors.blue,
                  ),
                  // Row 2 (incomplete trailing row of 2 items): short + medium
                  Container(
                    key: const ValueKey('c3'),
                    height: 50,
                    color: Colors.orange,
                  ),
                  Container(
                    key: const ValueKey('c4'),
                    height: 80,
                    color: Colors.purple,
                  ),
                ],
              ),
            ),
          ),
        ),
      );

      final r0 = tester.getRect(find.byKey(const ValueKey('c0')));
      final r1 = tester.getRect(find.byKey(const ValueKey('c1')));
      final r2 = tester.getRect(find.byKey(const ValueKey('c2')));
      final r3 = tester.getRect(find.byKey(const ValueKey('c3')));
      final r4 = tester.getRect(find.byKey(const ValueKey('c4')));

      // Same column widths across all items including trailing row.
      expect(r1.width, closeTo(r0.width, 0.01));
      expect(r2.width, closeTo(r0.width, 0.01));
      expect(r3.width, closeTo(r0.width, 0.01));
      expect(r4.width, closeTo(r0.width, 0.01));
      expect(r3.left, closeTo(r0.left, 0.01));
      expect(r4.left, closeTo(r1.left, 0.01));

      // Row 1 equal height (= 140), Row 2 equal height (= 80).
      expect(r0.top, r1.top);
      expect(r1.top, r2.top);
      expect(r0.height, closeTo(140, 0.01));
      expect(r1.height, closeTo(140, 0.01));
      expect(r2.height, closeTo(140, 0.01));

      expect(r3.top, r4.top);
      expect(r3.height, closeTo(80, 0.01));
      expect(r4.height, closeTo(80, 0.01));
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'ThudoFilterPill lays out horizontally in a single row inside Wrap under FTheme',
    (tester) async {
      await tester.binding.setSurfaceSize(const Size(800, 400));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      await tester.pumpWidget(
        MaterialApp(
          theme: ThudoTheme.dark(),
          home: FTheme(
            data: FTheme.neutral.dark.desktop,
            platform: FPlatformVariant.macOS,
            child: Scaffold(
              body: Padding(
                padding: const EdgeInsets.all(16),
                child: Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    ThudoFilterPill(
                      key: const ValueKey('tab-all'),
                      label: '全部新闻',
                      selected: true,
                      onPressed: () {},
                    ),
                    ThudoFilterPill(
                      key: const ValueKey('tab-fav'),
                      label: '我的收藏',
                      selected: false,
                      onPressed: () {},
                    ),
                    ThudoFilterPill(
                      key: const ValueKey('tab-sub'),
                      label: '我的订阅',
                      selected: false,
                      onPressed: () {},
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      );

      final allRect = tester.getRect(find.byKey(const ValueKey('tab-all')));
      final favRect = tester.getRect(find.byKey(const ValueKey('tab-fav')));
      final subRect = tester.getRect(find.byKey(const ValueKey('tab-sub')));

      // All three pills sit on the same horizontal row, left-to-right.
      expect(favRect.top, closeTo(allRect.top, 0.01));
      expect(subRect.top, closeTo(allRect.top, 0.01));
      expect(favRect.left, greaterThan(allRect.right));
      expect(subRect.left, greaterThan(favRect.right));
      expect(allRect.width, lessThan(200));
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'ServiceCard places status time, info icon, and refresh button aligned in top-right header',
    (tester) async {
      await tester.binding.setSurfaceSize(const Size(420, 300));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      const service = ServiceItem(
        id: 'learn',
        title: '网络学堂',
        category: ServiceCategory.academics,
        status: ServiceStatus.available,
        capabilities: ['read_courses'],
      );

      await tester.pumpWidget(
        MaterialApp(
          theme: ThudoTheme.dark(),
          home: FTheme(
            data: FTheme.neutral.dark.desktop,
            platform: FPlatformVariant.macOS,
            child: Scaffold(
              body: Padding(
                padding: const EdgeInsets.all(16),
                child: SizedBox(
                  width: 320,
                  child: ServiceCard(
                    service: service,
                    preview: ServiceGlancePreview(
                      serviceId: 'learn',
                      enabled: true,
                      autoRefresh: false,
                      load: (_) async => const ServiceGlanceData(
                        headline: '9 门在修课程',
                        detail: '工程硕士数学 · 中国式现代化的理论与实践',
                        source: 'cache',
                        status: 'ready',
                        generatedAt: '2026-10-04T11:47:00Z',
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      final titleRect = tester.getRect(find.text('网络学堂'));
      final headlineRect = tester.getRect(find.text('9 门在修课程'));
      final statusRect = tester.getRect(find.byType(ThudoCardHeaderStatusPill));
      final infoRect = tester.getRect(find.byType(ThudoCardHeaderInfoIcon));
      final refreshRect = tester.getRect(
        find.byType(ThudoCardHeaderIconButton),
      );

      // Status, info, and refresh sit in the top header row above the headline.
      expect(statusRect.center.dy, closeTo(titleRect.center.dy, 2.0));
      expect(infoRect.center.dy, closeTo(titleRect.center.dy, 2.0));
      expect(refreshRect.center.dy, closeTo(titleRect.center.dy, 2.0));
      expect(infoRect.center.dy, closeTo(refreshRect.center.dy, 0.5));
      expect(infoRect.height, closeTo(refreshRect.height, 0.5));
      expect(refreshRect.bottom, lessThanOrEqualTo(headlineRect.top));

      // Ordered left-to-right: title -> status -> info -> refresh.
      expect(statusRect.left, greaterThan(titleRect.right));
      expect(infoRect.left, greaterThanOrEqualTo(statusRect.right));
      expect(refreshRect.left, greaterThanOrEqualTo(infoRect.right));
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'ThudoPageScaffold with maxWidth aligns header title with body content on wide desktop',
    (tester) async {
      await tester.binding.setSurfaceSize(const Size(1800, 720));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      await tester.pumpWidget(
        MaterialApp(
          theme: ThudoTheme.dark(),
          home: FTheme(
            data: FTheme.neutral.dark.desktop,
            platform: FPlatformVariant.macOS,
            child: ThudoPageScaffold(
              title: const Text('校园资讯'),
              maxWidth: ThudoBreakpoints.maxContentWidth,
              showBackButton: false,
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Container(
                  key: const ValueKey('body-card'),
                  height: 80,
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      final titleRect = tester.getRect(find.text('校园资讯'));
      final bodyRect = tester.getRect(find.byKey(const ValueKey('body-card')));

      // Header title and body share the same centered maxWidth column
      // (within FHeader.nested's desktop horizontal padding).
      expect(titleRect.left, closeTo(bodyRect.left, 8.0));
      expect(titleRect.left, greaterThan(100));
      expect(bodyRect.width, closeTo(ThudoBreakpoints.maxContentWidth - 32, 2.0));
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'ServiceCard displays 办事待办 for thos todo card and 网上服务大厅 as source detail',
    (tester) async {
      await tester.binding.setSurfaceSize(const Size(420, 300));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      const thosService = ServiceItem(
        id: 'thos',
        title: '网上服务大厅',
        category: ServiceCategory.administration,
        status: ServiceStatus.available,
        capabilities: ['read_pending'],
      );

      await tester.pumpWidget(
        MaterialApp(
          theme: ThudoTheme.dark(),
          home: FTheme(
            data: FTheme.neutral.dark.desktop,
            platform: FPlatformVariant.macOS,
            child: Scaffold(
              body: Padding(
                padding: const EdgeInsets.all(16),
                child: SizedBox(
                  width: 320,
                  child: ServiceCard(
                    service: thosService,
                    preview: ServiceGlancePreview(
                      serviceId: 'thos',
                      enabled: true,
                      autoRefresh: false,
                      load: (_) async => const ServiceGlanceData(
                        headline: '暂无待办',
                        detail: '办事大厅',
                        source: 'live',
                        status: 'ready',
                        generatedAt: '2026-10-04T12:16:00Z',
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('办事待办'), findsOneWidget);
      expect(find.text('暂无待办'), findsOneWidget);
      expect(find.text('网上服务大厅'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );
}
