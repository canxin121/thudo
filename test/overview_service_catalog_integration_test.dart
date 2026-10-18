import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:forui/forui.dart';
import 'package:shuimuli/core/core.dart';
import 'package:shuimuli/data/service_catalog_repository.dart';
import 'package:shuimuli/features/overview/overview_page.dart';
import 'package:shuimuli/features/services/service_detail_page.dart';
import 'package:shuimuli/features/services/service_catalog_page.dart';
import 'package:shuimuli/features/services/service_models.dart';
import 'package:shuimuli/features/services/widgets/service_card.dart';
import 'package:shuimuli/src/rust/api/service_catalog.dart' as service_catalog_api;

void main() {
  testWidgets('catalog retry repairs the shared home and services state', (
    tester,
  ) async {
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.binding.setSurfaceSize(const Size(1200, 900));
    var loads = 0;
    var overviewRetries = 0;
    final repository = ServiceCatalogRepository(
      loadBridgeCatalog: () async {
        loads++;
        if (loads == 1) throw StateError('Synthetic catalog read failure');
        return {
          'services': [
            {
              'id': 'learn',
              'title': '网络学堂',
              'category': 'academic',
              'availability': 'available',
              'visibleByDefault': true,
              'capabilities': ['read_courses'],
            },
          ],
        };
      },
    );
    await tester.pumpWidget(
      MaterialApp(
        theme: ShuimuliTheme.light(),
        home: FTheme(
          data: FTheme.neutral.light.desktop,
          platform: FPlatformVariant.macOS,
          child: OverviewPage(
            serviceCatalogRepository: repository,
            onRetry: () => overviewRetries++,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(loads, 1);
    await tester.tap(find.text('服务').first);
    await tester.pumpAndSettle();
    expect(tester.widget<ServiceCatalogPage>(find.byType(ServiceCatalogPage)).onBack, isNull);
    expect(loads, 1);
    expect(find.byType(ServiceCard), findsNothing);

    await tester.tap(find.text('重试'));
    await tester.pumpAndSettle();
    expect(find.text('网络学堂'), findsOneWidget);
    expect(loads, 2);
    expect(overviewRetries, 0);

    await tester.tap(find.text('概览').first);
    await tester.pumpAndSettle();
    expect(find.byType(ServiceCard), findsOneWidget);
    expect(find.text('网络学堂'), findsOneWidget);
    expect(loads, 2);
    expect(tester.takeException(), isNull);
  });

  testWidgets('overview service destination loads the Rust catalog boundary', (
    tester,
  ) async {
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.binding.setSurfaceSize(const Size(1200, 900));

    const payload = service_catalog_api.ServiceCatalogDto(
      services: [
        service_catalog_api.ServiceCatalogEntryDto(
          id: 'registrar',
          category: 'academic',
          categoryDisplayNameKey: 'service_category.academic',
          presentation: service_catalog_api.ServicePresentationDto(
            displayName: '教务系统',
            displayNameKey: 'service.registrar.name',
            iconKey: 'school',
          ),
          availability: 'requires_service_session',
          authenticationSource: 'identity_session',
          visibleByDefault: true,
          capabilities: [
            service_catalog_api.ServiceCapabilityMetadataDto(
              key: 'read_courses',
              displayNameKey: 'service_capability.read_courses',
              access: 'read',
              authentication: 'identity_and_service_session',
            ),
          ],
        ),
      ],
    );
    ServiceAction? selectedAction;
    final repository = ServiceCatalogRepository(
      loadBridgeCatalog: () async => payload,
    );

    await tester.pumpWidget(
      MaterialApp(
        theme: ShuimuliTheme.light(),
        home: FTheme(
          data: FTheme.neutral.light.desktop,
          platform: FPlatformVariant.macOS,
          child: OverviewPage(
            serviceCatalogRepository: repository,
            onServiceAction: (_, action) => selectedAction = action,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.text('服务').first);
    await tester.pumpAndSettle();

    expect(find.byType(ServiceCard), findsOneWidget);
    expect(find.text('教务系统'), findsOneWidget);
    expect(find.text('需建立服务会话'), findsOneWidget);

    await tester.tap(find.byType(ServiceCard));
    await tester.pumpAndSettle();
    // The application callback opens the full workspace for service-session
    // flows. The isolated overview test only verifies that the card produces
    // the audited open-page action; the workspace owns the connection button
    // and any subsequent verification.
    expect(selectedAction?.id, 'open_page');
  });

  testWidgets('opens a catalog detail route and returns to the service list', (
    tester,
  ) async {
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.binding.setSurfaceSize(const Size(1200, 900));

    const payload = service_catalog_api.ServiceCatalogDto(
      services: [
        service_catalog_api.ServiceCatalogEntryDto(
          id: 'library',
          category: 'library',
          categoryDisplayNameKey: 'service_category.library',
          presentation: service_catalog_api.ServicePresentationDto(
            displayName: '图书馆',
            displayNameKey: 'service.library.name',
            iconKey: 'local_library',
          ),
          availability: 'not_configured',
          visibleByDefault: true,
          capabilities: [
            service_catalog_api.ServiceCapabilityMetadataDto(
              key: 'read_library_areas',
              displayNameKey: 'service_capability.read_library_areas',
              access: 'read',
              authentication: 'identity_and_service_session',
            ),
          ],
        ),
      ],
    );
    final repository = ServiceCatalogRepository(
      loadBridgeCatalog: () async => payload,
    );

    await tester.pumpWidget(
      MaterialApp(
        theme: ShuimuliTheme.light(),
        home: FTheme(
          data: FTheme.neutral.light.desktop,
          platform: FPlatformVariant.macOS,
          child: OverviewPage(serviceCatalogRepository: repository),
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.text('服务').first);
    await tester.pumpAndSettle();
    await tester.tap(find.byType(ServiceCard));
    await tester.pumpAndSettle();

    expect(find.byType(ServiceDetailPage), findsOneWidget);
    expect(find.text('图书馆'), findsWidgets);
    expect(find.text('未配置'), findsWidgets);

    await tester.tap(find.bySemanticsLabel('返回'));
    await tester.pumpAndSettle();

    expect(find.byType(ServiceDetailPage), findsNothing);
    expect(find.byType(ServiceCard), findsOneWidget);
  });
}
