import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:forui/forui.dart';
import 'package:shuimuli/core/core.dart';
import 'package:shuimuli/data/experience_preferences.dart';
import 'package:shuimuli/data/service_catalog_repository.dart';
import 'package:shuimuli/features/overview/overview_data.dart';
import 'package:shuimuli/features/overview/overview_page.dart';
import 'package:shuimuli/features/services/service_models.dart';

class ChangingCatalog extends ServiceCatalogRepository {
  ChangingCatalog() : super(loadBridgeCatalog: () async => null);
  bool proven = false;
  int reads = 0;

  @override
  Future<List<ServiceItem>> load() async {
    reads++;
    return [
      ServiceItem(
        id: 'learn',
        title: '网络学堂',
        category: ServiceCategory.academics,
        status: proven ? ServiceStatus.available : ServiceStatus.unavailable,
        availability: proven ? 'available' : 'requires_service_session',
        capabilities: proven ? const ['read_courses'] : const [],
      ),
    ];
  }
}

Widget host(Widget child) => MaterialApp(
  theme: ShuimuliTheme.light(),
  home: FTheme(
    data: FTheme.neutral.light.desktop,
    platform: .macOS,
    child: child,
  ),
);

void main() {
  testWidgets(
    'experience homepage refreshes local capabilities after overview proves a service',
    (tester) async {
      final catalog = ChangingCatalog();
      var previews = 0;
      Widget page(OverviewData data) => host(
        OverviewPage(
          data: data,
          serviceCatalogRepository: catalog,
          onLoadServiceGlance: (id) async {
            expect(id, 'learn');
            previews++;
            return const ServiceGlanceData(
              headline: '4 门课程',
              detail: '合成课程概况',
              source: 'cache',
              status: 'ready',
              generatedAt: '2026-09-21T10:00:00Z',
            );
          },
        ),
      );
      await tester.pumpWidget(page(const OverviewData.loading()));
      await tester.pump();
      expect(catalog.reads, 1);
      expect(previews, 0);
      catalog.proven = true;
      await tester.pumpWidget(
        page(const OverviewData(source: OverviewSource.live)),
      );
      await tester.pump();
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      expect(catalog.reads, 2);
      expect(previews, 1);
      expect(find.text('4 门课程'), findsOneWidget);
      expect(find.text('合成课程概况'), findsOneWidget);
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets(
    'experience homepage shows the service catalog before overview resolves and starts summaries independently',
    (tester) async {
      final catalog = ChangingCatalog()..proven = true;
      var previews = 0;
      await tester.pumpWidget(
        host(
          OverviewPage(
            data: const OverviewData.loading(),
            serviceCatalogRepository: catalog,
            onLoadServiceGlance: (_) async {
              previews++;
              return const ServiceGlanceData(
                headline: '4 门课程',
                detail: '合成课程概况',
                source: 'cache',
                status: 'ready',
                generatedAt: '2026-09-21T10:00:00Z',
              );
            },
          ),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      await tester.pump();
      // The local catalog and its summaries do not wait for the courses/todos
      // read to finish; each summary reports its own progress and result.
      expect(find.text('网络学堂'), findsOneWidget);
      expect(previews, 1);
      expect(find.text('4 门课程'), findsOneWidget);
      await tester.pumpWidget(const SizedBox());
    },
  );
}
