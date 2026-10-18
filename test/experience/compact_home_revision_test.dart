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
import 'package:shuimuli/features/services/service_models.dart';
import 'package:shuimuli/features/services/widgets/service_card.dart';
import 'package:shuimuli/features/thos/thos_pending.dart';
import 'package:shuimuli/state/thos_controller.dart';

import '../support/inspection_rendering.dart';

const _services = [
  ServiceItem(
    id: 'campus_card',
    title: '校园卡',
    category: ServiceCategory.campus,
    status: ServiceStatus.available,
    capabilities: ['read_card_balance'],
  ),
  ServiceItem(
    id: 'electricity',
    title: '宿舍电费',
    category: ServiceCategory.life,
    status: ServiceStatus.available,
    capabilities: ['read_electricity_remainder'],
  ),
  ServiceItem(
    id: 'learn',
    title: '网络学堂',
    category: ServiceCategory.academics,
    status: ServiceStatus.available,
    capabilities: ['read_courses'],
  ),
];

class _Catalog extends ServiceCatalogRepository {
  _Catalog() : super(loadBridgeCatalog: () async => null);
  @override
  Future<List<ServiceItem>> load() async => _services;
}

class _Todos extends ThosPendingController {
  @override
  Future<ThosPending> build() async => const ThosPending(
    items: [
      ThosTask(
        id: 'todo-1',
        title: '研究生选课申请',
        status: '退回修改',
        node: '导师审核',
        date: '2026-10-04',
      ),
    ],
    reportedTodoCount: 1,
    complete: true,
    generatedAt: '2026-10-04T00:00:00Z',
    source: 'live',
    status: 'ready',
  );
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

void main() {
  testWidgets('empty home keeps compact equal columns at narrow widths', (
    tester,
  ) async {
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await loadInspectionFonts(tester);
    final capture = GlobalKey();
    final catalog = _Catalog();
    for (final width in [320.0, 390.0]) {
      for (final dark in [false, true]) {
        for (final scale in [1.0, 1.8]) {
          await tester.binding.setSurfaceSize(Size(width, 1000));
          final theme = dark ? ShuimuliTheme.dark() : ShuimuliTheme.light();
          await tester.pumpWidget(
            ProviderScope(
              overrides: [thosPendingProvider.overrideWith(_EmptyTodos.new)],
              child: MaterialApp(
                theme: theme.copyWith(
                  textTheme: theme.textTheme.apply(
                    fontFamily: 'ExperienceInspection',
                  ),
                ),
                home: FTheme(
                  data: dark
                      ? FTheme.neutral.dark.touch
                      : FTheme.neutral.light.touch,
                  platform: FPlatformVariant.iOS,
                  child: MediaQuery(
                    data: MediaQueryData(textScaler: TextScaler.linear(scale)),
                    child: RepaintBoundary(
                      key: capture,
                      child: OverviewPage(
                        data: const OverviewData(source: OverviewSource.live),
                        todosSection: ThosTodoCard(onViewAll: () {}),
                        preferences: const DashboardPreferences(
                          autoRefresh: false,
                          preload: false,
                        ),
                        serviceCatalogRepository: catalog,
                      ),
                    ),
                  ),
                ),
              ),
            ),
          );
          await tester.pumpAndSettle();
          final courses = tester.getRect(find.byType(TodayCoursesCard));
          final todos = tester.getRect(find.byType(ThosTodoCard));
          expect(courses.top, todos.top);
          expect(courses.width, closeTo(todos.width, 0.1));
          expect(courses.height, lessThan(scale == 1 ? 130 : 180));
          expect(todos.height, lessThan(scale == 1 ? 130 : 180));
          expect(find.text('今天没有课程'), findsOneWidget);
          expect(find.text('暂无待办'), findsOneWidget);
          expect(
            tester.takeException(),
            isNull,
            reason: '$width dark=$dark scale=$scale',
          );
          if (width == 320 && scale == 1) {
            await captureInspection(
              tester,
              capture,
              'compact-empty-home-${dark ? 'dark' : 'light'}',
            );
          }
        }
      }
    }
    await tester.pumpWidget(
      MaterialApp(
        theme: ShuimuliTheme.light(),
        home: const Scaffold(
          body: SizedBox(
            width: 145,
            child: TodoCard(
              items: [],
              completed: [],
              source: OverviewSource.live,
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('今天没有待办'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'narrow home keeps two columns and renders flat content in both themes',
    (tester) async {
      addTearDown(() => tester.binding.setSurfaceSize(null));
      await loadInspectionFonts(tester);
      final catalog = _Catalog();
      final capture = GlobalKey();
      var reads = 0;
      for (final width in [320.0, 390.0, 1280.0]) {
        for (final dark in [false, true]) {
          for (final scale in [1.0, 1.8]) {
            await tester.binding.setSurfaceSize(Size(width, 1000));
            final theme = dark ? ShuimuliTheme.dark() : ShuimuliTheme.light();
            await tester.pumpWidget(
              ProviderScope(
                overrides: [thosPendingProvider.overrideWith(_Todos.new)],
                child: MaterialApp(
                  theme: theme.copyWith(
                    textTheme: theme.textTheme.apply(
                      fontFamily: 'ExperienceInspection',
                    ),
                  ),
                  home: FTheme(
                    data: dark
                        ? FTheme.neutral.dark.touch
                        : FTheme.neutral.light.touch,
                    platform: FPlatformVariant.iOS,
                    child: MediaQuery(
                      data: MediaQueryData(
                        textScaler: TextScaler.linear(scale),
                      ),
                      child: RepaintBoundary(
                        key: capture,
                        child: OverviewPage(
                          data: const OverviewData(
                            source: OverviewSource.live,
                            courses: [
                              Course(
                                startTime: '09:00',
                                endTime: '10:35',
                                title: '数据库原理',
                                location: '六教 6A201',
                                accent: Colors.blue,
                              ),
                            ],
                          ),
                          todosSection: ThosTodoCard(onViewAll: () {}),
                          preferences: const DashboardPreferences(
                            autoRefresh: false,
                            preload: true,
                            pinnedServices: [
                              'campus_card',
                              'electricity',
                              'learn',
                            ],
                          ),
                          serviceCatalogRepository: catalog,
                          onLoadServiceGlance: (id) async {
                            reads++;
                            return ServiceGlanceData(
                              headline: id == 'learn' ? '8 门课程' : '¥123.45',
                              detail: id == 'learn' ? '秋季学期' : '可用余额',
                              source: 'cache',
                              status: 'stale',
                              generatedAt: '2026-10-04T00:00:00Z',
                            );
                          },
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            );
            await tester.pumpAndSettle();
            final course = tester.getRect(find.byType(TodayCoursesCard));
            final todo = tester.getRect(find.byType(ThosTodoCard));
            expect(course.top, todo.top);
            expect(course.width, closeTo(todo.width, 0.1));
            final cards = find.byType(ServiceCard);
            final first = tester.getRect(cards.at(0));
            final second = tester.getRect(cards.at(1));
            expect(first.top, second.top);
            expect(first.width, closeTo(second.width, 0.1));
            expect(second.right, lessThanOrEqualTo(width));
            expect(find.text('入口摘要'), findsNothing);
            expect(find.textContaining('本地缓存'), findsNothing);
            expect(find.text('数据库原理'), findsOneWidget);
            expect(find.byType(ServiceGlancePreview), findsNWidgets(3));
            expect(
              tester.takeException(),
              isNull,
              reason: '$width dark=$dark scale=$scale',
            );
            if (scale == 1) {
              await captureInspection(
                tester,
                capture,
                'compact-home-${width.toInt()}-${dark ? 'dark' : 'light'}',
              );
            }
          }
        }
      }
      // Resizing and changing the theme must retain the already loaded previews.
      expect(reads, 3);
      await tester.pumpWidget(const SizedBox());
      await tester.pumpAndSettle();
    },
  );
}
