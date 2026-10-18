import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:forui/forui.dart';
import 'package:shuimuli/core/core.dart';
import 'package:shuimuli/data/service_catalog_repository.dart';
import 'package:shuimuli/features/services/service_catalog_page.dart';
import 'package:shuimuli/features/services/widgets/service_card.dart';
import 'package:shuimuli/features/services/widgets/service_state_views.dart';

class _Entry {
  const _Entry({
    required this.id,
    required this.category,
    required this.title,
    this.shortDescription,
    this.iconKey,
    this.availability = 'available',
    this.visibleByDefault = true,
    this.capabilities = const [],
  });

  final String id;
  final String category;
  final String title;
  final String? shortDescription;
  final String? iconKey;
  final String availability;
  final bool visibleByDefault;
  final List<String> capabilities;
}

class _Catalog {
  const _Catalog(this.entries);

  final List<_Entry> entries;
}

void main() {
  testWidgets('renders the cards returned by the Rust-backed repository', (
    tester,
  ) async {
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.binding.setSurfaceSize(const Size(900, 700));

    final repository = ServiceCatalogRepository(
      loadBridgeCatalog: () async => const _Catalog([
        _Entry(
          id: 'tunet',
          category: 'network',
          title: '校园网',
          shortDescription: '已连接',
          iconKey: 'wifi',
          availability: 'available',
          visibleByDefault: true,
          capabilities: ['read_network_status'],
        ),
      ]),
    );

    await tester.pumpWidget(_host(ServiceCatalogPage(repository: repository)));
    await tester.pumpAndSettle();

    expect(find.byType(ServiceCard), findsOneWidget);
    expect(find.text('校园网'), findsOneWidget);
  });

  testWidgets('shows a source error when Rust returns no live services', (
    tester,
  ) async {
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.binding.setSurfaceSize(const Size(390, 844));

    final repository = ServiceCatalogRepository(
      loadBridgeCatalog: () async => const _Catalog([]),
    );

    await tester.pumpWidget(_host(ServiceCatalogPage(repository: repository)));
    await tester.pumpAndSettle();

    expect(find.byType(ServiceErrorState), findsOneWidget);
    expect(find.byType(ServiceCard), findsNothing);
    expect(find.text('服务暂时无法显示'), findsOneWidget);
  });

  testWidgets('keeps bridge errors actionable through the page retry', (
    tester,
  ) async {
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.binding.setSurfaceSize(const Size(900, 700));

    var loadCount = 0;
    var retryCount = 0;
    final repository = ServiceCatalogRepository(
      loadBridgeCatalog: () async {
        loadCount++;
        if (loadCount == 1) {
          throw StateError('bridge detail must stay outside the UI');
        }
        return const _Catalog([
          _Entry(
            id: 'tunet',
            category: 'network',
            title: '校园网',
            availability: 'available',
            visibleByDefault: true,
            capabilities: ['read_network_status'],
          ),
        ]);
      },
    );

    await tester.pumpWidget(
      _host(
        ServiceCatalogPage(repository: repository, onRetry: () => retryCount++),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.byType(ServiceErrorState), findsOneWidget);
    expect(find.text('服务暂时无法显示'), findsOneWidget);
    await tester.tap(find.text('重试'));
    await tester.pumpAndSettle();

    expect(loadCount, 2);
    expect(retryCount, 1);
    expect(find.byType(ServiceCard), findsOneWidget);
    expect(find.text('校园网'), findsOneWidget);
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
