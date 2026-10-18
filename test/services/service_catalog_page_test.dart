import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:forui/forui.dart';
import 'package:shuimuli/core/core.dart';
import 'package:shuimuli/features/services/service_catalog_page.dart';
import 'package:shuimuli/features/services/service_models.dart';
import 'package:shuimuli/features/services/widgets/service_card.dart';
import 'package:shuimuli/features/services/widgets/service_state_views.dart';

void main() {
  testWidgets('renders cards, filters by category, and exposes card taps', (
    tester,
  ) async {
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.binding.setSurfaceSize(const Size(1200, 900));

    ServiceCategory? changedCategory;
    ServiceItem? tappedService;
    final services = [
      const ServiceItem(
        id: 'network',
        title: '校园网',
        summary: '连接状态',
        category: ServiceCategory.connectivity,
        icon: ServiceIcon.wifi,
        status: ServiceStatus.available,
      ),
      const ServiceItem(
        id: 'library',
        title: '图书馆',
        category: ServiceCategory.library,
        icon: ServiceIcon.library,
        status: ServiceStatus.degraded,
      ),
      const ServiceItem(
        id: 'card',
        title: '校园卡',
        category: ServiceCategory.campus,
        icon: ServiceIcon.campusCard,
        status: ServiceStatus.unknown,
      ),
    ];

    await tester.pumpWidget(
      _host(
        ServiceCatalogPage(
          state: ServiceCatalogState.ready(services),
          subtitle: '常用服务',
          onCategoryChanged: (category) => changedCategory = category,
          onServiceTap: (service) => tappedService = service,
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.byType(ServiceCard), findsNWidgets(3));
    expect(
      find.byKey(const ValueKey<String>('service-category-all')),
      findsOneWidget,
    );

    await tester.tap(
      find.byKey(const ValueKey<String>('service-category-connectivity')),
    );
    await tester.pumpAndSettle();

    expect(changedCategory, ServiceCategory.connectivity);
    expect(find.byType(ServiceCard), findsOneWidget);
    await tester.tap(find.text('校园网'));
    await tester.pumpAndSettle();
    expect(tappedService?.id, 'network');

    await tester.binding.setSurfaceSize(const Size(390, 844));
    await tester.pumpAndSettle();
    expect(find.byType(ServiceCard), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('renders loading, empty, and error states', (tester) async {
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.binding.setSurfaceSize(const Size(900, 700));

    await tester.pumpWidget(
      _host(const ServiceCatalogPage(state: ServiceCatalogState.loading())),
    );
    await tester.pumpAndSettle();
    expect(find.byType(ServiceCardSkeleton), findsNWidgets(6));

    await tester.pumpWidget(
      _host(ServiceCatalogPage(state: ServiceCatalogState.ready(const []))),
    );
    await tester.pumpAndSettle();
    expect(find.byType(ServiceErrorState), findsOneWidget);
    expect(find.text('服务目录未确认'), findsOneWidget);

    var retryCount = 0;
    await tester.pumpWidget(
      _host(
        ServiceCatalogPage(
          state: const ServiceCatalogState.error('服务暂时无法显示'),
          onRetry: () => retryCount++,
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.byType(ServiceErrorState), findsOneWidget);
    expect(find.text('服务暂时无法显示'), findsOneWidget);
    await tester.tap(find.text('重试'));
    await tester.pumpAndSettle();
    expect(retryCount, 1);
  });
}

Widget _host(Widget child) {
  return MaterialApp(
    theme: ShuimuliTheme.light(),
    home: FTheme(
      data: FTheme.neutral.light.desktop,
      platform: FPlatformVariant.macOS,
      child: child,
    ),
  );
}
