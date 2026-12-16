import 'dart:async';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:forui/forui.dart';
import 'package:thudo/app.dart';
import 'package:thudo/core/core.dart';
import 'package:thudo/data/experience_preferences.dart';
import 'package:thudo/data/service_catalog_repository.dart';
import 'package:thudo/features/overview/overview_data.dart';
import 'package:thudo/features/overview/overview_page.dart';
import 'package:thudo/features/overview/widgets/service_glance_preview.dart';
import 'package:thudo/features/services/service_models.dart';
import 'package:thudo/features/services/service_workspace_page.dart';
import 'package:thudo/features/services/widgets/service_action_views.dart';
import 'package:thudo/features/services/widgets/service_card.dart';
import 'package:thudo/state/campus_auth_controller.dart';
import '../functional_pages/functional_pages_test.dart' as fixtures;

Widget host(Widget child) => MaterialApp(
  theme: ThudoTheme.light(),
  home: FTheme(
    data: FTheme.neutral.light.desktop,
    platform: .macOS,
    child: child,
  ),
);

ServiceItem service({String availability = 'load_on_demand'}) => ServiceItem(
  id: 'learn',
  title: '网络学堂',
  category: ServiceCategory.academics,
  availability: availability,
  status: availability == 'available'
      ? ServiceStatus.available
      : ServiceStatus.unknown,
  capabilities: availability == 'requires_second_factor'
      ? const []
      : const ['read_courses'],
);

class LazyCatalog extends ServiceCatalogRepository {
  LazyCatalog() : super(loadBridgeCatalog: () async => null);
  @override
  Future<List<ServiceItem>> load() async => [service()];
}

Map<String, Object?> wire({
  String id = 'learn',
  String capability = 'read_courses',
  String access = 'read',
}) => {
  'services': [
    {
      'id': id,
      'category': 'academics',
      'presentation': {'displayName': '合成服务'},
      'visibleByDefault': true,
      'authenticationSource': 'identity_session',
      'availability': 'load_on_demand',
      'capabilities': [
        {
          'key': capability,
          'displayNameKey': 'fixture.read',
          'access': access,
          'authentication': 'identity_and_service_session',
        },
      ],
    },
  ],
};

void main() {
  test(
    'experience autoload decoder distinguishes lazy read authorization from connected proof',
    () {
      final value = ServiceCatalogMapper.fromBridge(wire()).single;
      expect(value.canRead, isTrue);
      expect(value.status, isNot(ServiceStatus.available));
      expect(value.availability, 'load_on_demand');
      expect(
        () => ServiceCatalogMapper.fromBridge(
          wire(capability: 'refresh', access: 'action'),
        ),
        throwsA(isA<ServiceCatalogRepositoryException>()),
      );
      expect(
        () => ServiceCatalogMapper.fromBridge(
          wire(id: 'usereg', capability: 'read_network_account'),
        ),
        throwsA(isA<ServiceCatalogRepositoryException>()),
      );
    },
  );

  testWidgets(
    'experience autoload workspace opens reader once with no connection step or redundant service headers',
    (tester) async {
      var reads = 0;
      var connections = 0;
      await tester.pumpWidget(
        host(
          ServiceWorkspacePage(
            serviceId: 'learn',
            embedded: true,
            loadCatalog: () async => [service()],
            connect: (_) async {
              connections++;
            },
            buildFeature: (_, _, _, _, _) => ServiceActionDialog<String>(
              title: '我的课程',
              load: () async {
                reads++;
                return '已读取课程内容';
              },
              contentBuilder: (_, text) => Text(text),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(reads, 1);
      expect(connections, 0);
      expect(find.text('已读取课程内容'), findsOneWidget);
      expect(find.text('网络学堂'), findsWidgets);
      expect(find.text('荷塘雨课堂'), findsOneWidget);
      expect(find.byType(AppBar), findsNothing);
      expect(find.byKey(const ValueKey('workspace-connect')), findsNothing);
    },
  );

  testWidgets(
    'experience autoload failed reader is not remounted or silently retried by status changes',
    (tester) async {
      var reads = 0;
      var catalogs = 0;
      await tester.pumpWidget(
        host(
          ServiceWorkspacePage(
            serviceId: 'learn',
            embedded: true,
            loadCatalog: () async => [
              service(
                availability: ++catalogs == 1 ? 'load_on_demand' : 'available',
              ),
            ],
            connect: (_) async =>
                throw StateError('must not call explicit connect'),
            buildFeature: (_, _, _, _, changed) => ServiceActionDialog<String>(
              title: '我的课程',
              load: () async {
                reads++;
                throw StateError('fixture failure');
              },
              onError: (_) => changed(),
              errorMessage: (_) => '合成读取失败',
              contentBuilder: (_, text) => Text(text),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(reads, 1);
      expect(catalogs, 2);
      expect(find.text('合成读取失败'), findsOneWidget);
    },
  );

  testWidgets(
    'experience autoload keeps genuine verification as an explicit action',
    (tester) async {
      var reads = 0;
      var connections = 0;
      await tester.pumpWidget(
        host(
          ServiceWorkspacePage(
            serviceId: 'learn',
            loadCatalog: () async => [
              service(availability: 'requires_second_factor'),
            ],
            connect: (_) async {
              connections++;
            },
            buildFeature: (_, _, _, _, _) {
              reads++;
              return const Text('must not render');
            },
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(reads, 0);
      expect(connections, 0);
      expect(find.text('继续验证'), findsOneWidget);
      expect(find.text('使用统一认证建立会话'), findsNothing);
    },
  );

  testWidgets(
    'experience autoload loading view uses spinner without a visible technical sentence',
    (tester) async {
      final semantics = tester.ensureSemantics();
      try {
        await tester.pumpWidget(
          host(
            const Scaffold(
              body: ServiceActionLoadingView(message: '正在读取教室状态…'),
            ),
          ),
        );
        expect(find.byType(ThudoActivityIndicator), findsOneWidget);
        expect(find.text('正在读取教室状态…'), findsNothing);
        expect(find.bySemanticsLabel('正在读取教室状态…'), findsWidgets);
      } finally {
        // Flutter verifies outstanding handles before addTearDown runs.
        semantics.dispose();
      }
    },
  );

  testWidgets(
    'experience autoload service summary starts independently while overview is still loading',
    (tester) async {
      var reads = 0;
      final pending = Completer<ServiceGlanceData>();
      await tester.pumpWidget(
        host(
          OverviewPage(
            data: const OverviewData.loading(),
            preferences: const DashboardPreferences(pinnedServices: ['learn']),
            serviceCatalogRepository: LazyCatalog(),
            onLoadServiceGlance: (_) {
              reads++;
              return pending.future;
            },
          ),
        ),
      );
      await tester.pump();
      await tester.pump();
      expect(reads, 1);
      expect(find.byType(ServiceGlancePreview), findsOneWidget);
      expect(find.descendant(of: find.byType(ServiceGlancePreview), matching: find.byType(ThudoActivityIndicator)), findsWidgets);
      pending.complete(
        const ServiceGlanceData(
          headline: '5 门课程',
          detail: '真实入口合成结果',
          source: 'cache',
          status: 'ready',
          generatedAt: '2026-09-21T00:00:00Z',
        ),
      );
      await tester.pump();
      await tester.pump();
      expect(find.text('5 门课程'), findsOneWidget);
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets(
    'experience autoload library reads the first verified area and time without a query click',
    (tester) async {
      final gateway = fixtures.FixtureGateway('library')
        ..populatedLibrary = true;
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            campusRuntimeProvider.overrideWith((ref) async => gateway),
          ],
          child: const ThudoApp(),
        ),
      );
      await tester.pumpAndSettle();
      final card = find.byWidgetPredicate(
        (widget) => widget is ServiceCard && widget.service.id == 'library',
      );
      await tester.ensureVisible(card);
      await tester.tap(card);
      await tester.pumpAndSettle();
      expect(gateway.calls['areas'], 1);
      expect(gateway.calls['segments'], 1);
      expect(gateway.calls['seats'], 1);
      expect(gateway.queriedSegment, BigInt.from(9001));
      expect(find.text('北馆 307 号座位'), findsOneWidget);
      expect(find.text('选择时间段后查询座位'), findsNothing);
      await tester.pumpWidget(const SizedBox());
    },
  );
}
