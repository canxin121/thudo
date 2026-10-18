import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:forui/forui.dart';
import 'package:shuimuli/core/core.dart';
import 'package:shuimuli/data/campus_runtime.dart';
import 'package:shuimuli/data/experience_preferences.dart';
import 'package:shuimuli/data/service_catalog_repository.dart';
import 'package:shuimuli/features/overview/overview_data.dart';
import 'package:shuimuli/features/overview/overview_page.dart';
import 'package:shuimuli/features/overview/widgets/overview_cards.dart';
import 'package:shuimuli/features/overview/widgets/service_glance_preview.dart';
import 'package:shuimuli/features/services/service_catalog_page.dart';
import 'package:shuimuli/features/services/service_models.dart';
import 'package:shuimuli/features/services/widgets/service_card.dart';
import 'package:shuimuli/features/thos/thos_pending.dart';
import 'package:shuimuli/state/thos_controller.dart';

import '../support/inspection_rendering.dart';

const _services = [
  ServiceItem(
    id: 'learn',
    title: '网络学堂',
    category: ServiceCategory.academics,
    status: ServiceStatus.available,
    capabilities: ['read_courses'],
  ),
  ServiceItem(
    id: 'registrar',
    title: '教务系统',
    category: ServiceCategory.academics,
    status: ServiceStatus.available,
    capabilities: ['read_grades'],
  ),
  ServiceItem(
    id: 'electricity',
    title: '宿舍电费',
    category: ServiceCategory.life,
    status: ServiceStatus.available,
    capabilities: ['read_electricity_remainder'],
  ),
  ServiceItem(
    id: 'campus_card',
    title: '校园卡',
    category: ServiceCategory.campus,
    status: ServiceStatus.available,
    capabilities: ['read_card_balance'],
  ),
  ServiceItem(
    id: 'info',
    title: '信息门户',
    category: ServiceCategory.campus,
    status: ServiceStatus.available,
    capabilities: ['read_announcements'],
  ),
  ServiceItem(
    id: 'usereg',
    title: '网络自助',
    category: ServiceCategory.connectivity,
    status: ServiceStatus.available,
  ),
];

ServiceGlanceData _glance(String id) => ServiceGlanceData(
  headline: id == 'info' ? '图书馆关于调整节假日开放时间的通知' : '¥123.45',
  detail: id == 'learn' ? '工程硕士数学 · 中国式现代化的理论与实践' : '可用余额',
  source: 'live',
  status: 'ready',
  generatedAt: '2026-10-04T00:00:00Z',
);

class _Catalog extends ServiceCatalogRepository {
  _Catalog() : super(loadBridgeCatalog: () async => null);
  @override
  Future<List<ServiceItem>> load() async => _services;
}

class _EmptyTodos extends ThosPendingController {
  @override
  Future<ThosPending> build() async => const ThosPending(
    items: [],
    reportedTodoCount: 0,
    complete: true,
    generatedAt: '2026-10-04T00:00:00Z',
    source: 'live',
    status: 'ready',
  );
}

Widget _host(Widget child, {bool dark = false, double scale = 1}) {
  final theme = dark ? ShuimuliTheme.dark() : ShuimuliTheme.light();
  return MaterialApp(
    theme: theme.copyWith(
      textTheme: theme.textTheme.apply(fontFamily: 'ExperienceInspection'),
    ),
    home: FTheme(
      data: dark ? FTheme.neutral.dark.desktop : FTheme.neutral.light.desktop,
      platform: FPlatformVariant.macOS,
      child: MediaQuery(
        data: MediaQueryData(textScaler: TextScaler.linear(scale)),
        child: child,
      ),
    ),
  );
}

void _expectUniformCards(WidgetTester tester) {
  final cards = find.byType(ServiceCard);
  final first = tester.getRect(cards.first);
  for (var index = 1; index < cards.evaluate().length; index++) {
    final next = tester.getRect(cards.at(index));
    expect(next.width, closeTo(first.width, 0.01));
    expect(next.height, closeTo(first.height, 0.01));
  }
  expect(tester.takeException(), isNull);
}

void main() {
  testWidgets(
    'uniform grid resizes loaded previews and reacts to taller content without remounting',
    (tester) async {
      addTearDown(() => tester.binding.setSurfaceSize(null));
      await loadInspectionFonts(tester);
      final pending = {
        for (final service in _services)
          service.id: Completer<ServiceGlanceData>(),
      };
      var reads = 0;
      for (final width in [1101.0, 320.0, 790.0, 521.0]) {
        await tester.binding.setSurfaceSize(Size(width, 1200));
        await tester.pumpWidget(
          _host(
            Scaffold(
              body: SingleChildScrollView(
                padding: const EdgeInsets.all(12),
                child: ShuimuliCardGrid(
                  minColumns: 2,
                  equalHeights: true,
                  gap: 12,
                  children: [
                    for (final service in _services)
                      ServiceCard(
                        key: ValueKey(service.id),
                        service: service,
                        compact: true,
                        preview: service.id == 'usereg'
                            ? null
                            : ServiceGlancePreview(
                                serviceId: service.id,
                                enabled: true,
                                autoRefresh: false,
                                load: (id) {
                                  reads++;
                                  return pending[id]!.future;
                                },
                              ),
                      ),
                  ],
                ),
              ),
            ),
          ),
        );
        await tester.pump();
        if (width == 1101) {
          _expectUniformCards(tester);
          for (final entry in pending.entries) {
            entry.value.complete(_glance(entry.key));
          }
        }
        await tester.pumpAndSettle();
        _expectUniformCards(tester);
        expect(reads, 5);
        final cards = find.byType(ServiceCard);
        final first = tester.getRect(cards.first);
        final second = tester.getRect(cards.at(1));
        expect(second.top, first.top);
        expect(second.left, closeTo(first.right + 12, 0.01));
        expect(find.text('图书馆关于调整节假日开放时间的通知'), findsOneWidget);
      }
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets(
    'home aligns both overview cards and all service cards across themes and text scales',
    (tester) async {
      addTearDown(() => tester.binding.setSurfaceSize(null));
      await loadInspectionFonts(tester);
      final catalog = _Catalog();
      final capture = GlobalKey();
      for (final width in [320.0, 790.0, 1280.0]) {
        for (final dark in [false, true]) {
          for (final scale in [1.0, 1.8]) {
            await tester.binding.setSurfaceSize(Size(width, 1100));
            await tester.pumpWidget(
              ProviderScope(
                overrides: [thosPendingProvider.overrideWith(_EmptyTodos.new)],
                child: _host(
                  RepaintBoundary(
                    key: capture,
                    child: OverviewPage(
                      data: const OverviewData(
                        source: OverviewSource.live,
                        courses: [
                          Course(
                            startTime: '09:00',
                            endTime: '10:35',
                            title: '工程硕士数学',
                            location: '三教 401',
                            accent: Colors.teal,
                          ),
                        ],
                      ),
                      todosSection: ThosTodoCard(onViewAll: () {}),
                      preferences: const DashboardPreferences(
                        autoRefresh: false,
                        preload: true,
                        pinnedServices: [
                          'learn',
                          'registrar',
                          'electricity',
                          'campus_card',
                          'info',
                          'usereg',
                        ],
                      ),
                      serviceCatalogRepository: catalog,
                      onLoadServiceGlance: (id) async => _glance(id),
                    ),
                  ),
                  dark: dark,
                  scale: scale,
                ),
              ),
            );
            await tester.pumpAndSettle();
            final courses = tester.getRect(find.byType(TodayCoursesCard));
            final todos = tester.getRect(find.byType(ThosTodoCard));
            expect(courses.top, todos.top);
            expect(courses.width, closeTo(todos.width, 0.01));
            expect(courses.height, closeTo(todos.height, 0.01));
            _expectUniformCards(tester);
            if (scale == 1 && (width == 320 || width == 790)) {
              await captureInspection(
                tester,
                capture,
                'aligned-home-${width.toInt()}-${dark ? 'dark' : 'light'}',
              );
            }
          }
        }
      }
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets(
    'catalog gives services without a preview the same card size as populated services',
    (tester) async {
      addTearDown(() => tester.binding.setSurfaceSize(null));
      await loadInspectionFonts(tester);
      final capture = GlobalKey();
      for (final width in [390.0, 790.0, 1280.0]) {
        await tester.binding.setSurfaceSize(Size(width, 1100));
        await tester.pumpWidget(
          _host(
            RepaintBoundary(
              key: capture,
              child: ServiceCatalogPage(
                state: ServiceCatalogState.ready(_services),
                onOpenLaundry: () {},
                previewBuilder: (_, service) => serviceSupportsGlance(service)
                    ? ServiceGlancePreview(
                        serviceId: service.id,
                        load: (id) async => _glance(id),
                        enabled: true,
                        autoRefresh: false,
                      )
                    : null,
              ),
            ),
            dark: true,
          ),
        );
        await tester.pumpAndSettle();
        expect(find.byType(ServiceCard), findsNWidgets(7));
        _expectUniformCards(tester);
        if (width == 790) {
          await captureInspection(tester, capture, 'aligned-catalog-dark');
        }
      }
      await tester.pumpWidget(const SizedBox());
    },
  );
}
