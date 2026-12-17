import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:forui/forui.dart';
import 'package:material_ui/material_ui.dart';
import 'package:thudo/core/core.dart';
import 'package:thudo/features/thos/thos_pending.dart';
import 'package:thudo/features/thos/thos_services.dart';
import 'package:thudo/features/thos/thos_task_lists.dart';
import 'package:thudo/state/thos_controller.dart';
import 'package:thudo/state/thukit_thos_controller.dart';
import 'package:thukit/read.dart' as provenance;
import 'package:thukit/service_hall.dart' as sdk;

class _StubThosPendingController extends ThosPendingController {
  _StubThosPendingController(this._loader);

  final Future<ThosPendingData> Function() _loader;
  int refreshCalls = 0;

  @override
  Future<ThosPendingData> build() => _loader();

  @override
  Future<void> refresh() async {
    refreshCalls++;
  }
}

class _StubThosServicesController extends ThosServicesController {
  _StubThosServicesController(this._loader);

  final Future<ThosServicesData> Function() _loader;
  int refreshCalls = 0;

  @override
  Future<ThosServicesData> build() => _loader();

  @override
  Future<void> refresh() async {
    refreshCalls++;
  }
}

class _StubThosTaskListController extends ThosTaskListController {
  _StubThosTaskListController(super.kind, this._loader);

  final Future<ThosTaskListData> Function() _loader;
  int refreshCalls = 0;

  @override
  Future<ThosTaskListData> build() => _loader();

  @override
  Future<void> refresh() async {
    refreshCalls++;
  }
}

class _FakeServiceHallSearch implements ThuKitServiceHallSearch {
  _FakeServiceHallSearch({required this.result});

  final sdk.ServiceHallDirectory result;
  String? lastKeyword;
  bool? lastOpenOnly;

  @override
  Future<provenance.ReadResult<sdk.ServiceHallDirectory>> searchServices({
    String? keyword,
    String? categoryIds,
    String? unitId,
    String? firstCharacter,
    String? department,
    String? kind,
    bool openOnly = false,
    bool forceRefresh = false,
  }) async {
    lastKeyword = keyword;
    lastOpenOnly = openOnly;
    return provenance.ReadResult<sdk.ServiceHallDirectory>(
      data: result,
      metadata: provenance.ReadMetadata(
        source: provenance.ReadSource.live,
        freshness: provenance.CacheFreshness.notApplicable,
        observedAt: DateTime.utc(2026, 12, 17, 10, 0),
        coverage: provenance.ReadCoverage.complete,
      ),
    );
  }

  @override
  Future<String> serviceWebViewUrl(String serviceId) async =>
      'https://thos.tsinghua.edu.cn/fp/view?m=fp#from=hall&serveID=$serviceId';
}

Future<void> _pumpPage(
  WidgetTester tester, {
  required Widget child,
  List<dynamic> overrides = const [],
}) async {
  tester.view.devicePixelRatio = 1;
  tester.view.physicalSize = const Size(1100, 900);
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);

  await tester.pumpWidget(
    ProviderScope(
      key: UniqueKey(),
      overrides: overrides.cast(),
      child: MaterialApp(
        theme: ThudoTheme.light(),
        home: FTheme(
          data: FTheme.neutral.light.desktop,
          platform: FPlatformVariant.macOS,
          child: child,
        ),
      ),
    ),
  );
  await tester.pump();
}

const _ts = '2026-12-17T08:30:00Z';

ThosTaskListData _emptyTaskList(String kind) => ThosTaskListData(
  kind: kind,
  items: const [],
  reportedTotal: 0,
  complete: true,
  generatedAt: _ts,
  source: 'live',
  status: 'ok',
);

void main() {
  group('ThosPendingPage', () {
    testWidgets('shows loading skeleton while pending tasks are loading', (
      tester,
    ) async {
      final completer = Completer<ThosPendingData>();
      await _pumpPage(
        tester,
        child: const ThosPendingPage(),
        overrides: [
          thosPendingProvider.overrideWith(
            () => _StubThosPendingController(() => completer.future),
          ),
        ],
      );

      expect(find.text('待我处理 · 网上服务大厅'), findsOneWidget);
      expect(find.byType(ThudoListSkeleton), findsOneWidget);
    });

    testWidgets('renders empty complete state with browse services CTA', (
      tester,
    ) async {
      await _pumpPage(
        tester,
        child: const ThosPendingPage(),
        overrides: [
          thosPendingProvider.overrideWith(
            () => _StubThosPendingController(
              () async => const ThosPendingData(
                items: [],
                reportedTodoCount: 0,
                complete: true,
                generatedAt: _ts,
                source: 'live',
                status: 'ok',
              ),
            ),
          ),
        ],
      );
      await tester.pumpAndSettle();

      expect(find.text('0 项待处理'), findsOneWidget);
      expect(find.text('暂无待我处理的事项'), findsOneWidget);
      expect(
        find.byKey(const ValueKey('thos-pending-browse-services')),
        findsOneWidget,
      );
    });

    testWidgets('renders pending tasks and triggers refresh on tap', (
      tester,
    ) async {
      final controller = _StubThosPendingController(
        () async => const ThosPendingData(
          items: [
            ThosTaskData(
              id: 'task-1',
              title: '研究生学籍异动申请',
              status: '待审批',
              node: '院系教务审核',
              date: '2026-12-16',
              progress: 50,
            ),
            ThosTaskData(
              id: 'task-2',
              title: '校园出入权限申请',
              status: '处理中',
              node: '保卫处复核',
              date: '2026-12-17',
            ),
          ],
          reportedTodoCount: 2,
          complete: true,
          generatedAt: _ts,
          source: 'live',
          status: 'ok',
        ),
      );
      await _pumpPage(
        tester,
        child: const ThosPendingPage(),
        overrides: [thosPendingProvider.overrideWith(() => controller)],
      );
      await tester.pumpAndSettle();

      expect(find.text('2 项待处理'), findsOneWidget);
      expect(find.text('研究生学籍异动申请'), findsOneWidget);
      expect(find.text('校园出入权限申请'), findsOneWidget);

      await tester.tap(find.byTooltip('刷新待办'));
      await tester.pumpAndSettle();
      expect(controller.refreshCalls, 1);
    });

    testWidgets('renders error state with retry action and session prompt', (
      tester,
    ) async {
      final controller = _StubThosPendingController(
        () async => throw Exception('服务暂时不可用'),
      );
      await _pumpPage(
        tester,
        child: const ThosPendingPage(),
        overrides: [thosPendingProvider.overrideWith(() => controller)],
      );
      await tester.pumpAndSettle();

      expect(find.byType(ThudoErrorStateCard), findsOneWidget);
      expect(find.text('重试'), findsOneWidget);
      await tester.tap(find.text('重试'));
      await tester.pumpAndSettle();
      expect(controller.refreshCalls, 1);

      // Session error shows login prompt
      final loginController = _StubThosPendingController(
        () async => throw Exception('统一认证会话已过期，请重新登录'),
      );
      await _pumpPage(
        tester,
        child: const ThosPendingPage(),
        overrides: [thosPendingProvider.overrideWith(() => loginController)],
      );
      await tester.pumpAndSettle();

      expect(find.text('登录后查看待办'), findsOneWidget);
      expect(find.text('登录'), findsOneWidget);
    });
  });

  group('ThosServicesPage', () {
    testWidgets('renders loading, empty, and error states', (tester) async {
      // Loading
      final completer = Completer<ThosServicesData>();
      await _pumpPage(
        tester,
        child: const ThosServicesPage(),
        overrides: [
          thosServicesProvider.overrideWith(
            () => _StubThosServicesController(() => completer.future),
          ),
        ],
      );
      expect(find.byType(ThudoListSkeleton), findsOneWidget);

      // Empty
      await _pumpPage(
        tester,
        child: const ThosServicesPage(),
        overrides: [
          thosServicesProvider.overrideWith(
            () => _StubThosServicesController(
              () async => const ThosServicesData(
                items: [],
                reportedTotal: 0,
                complete: true,
                generatedAt: _ts,
                source: 'live',
                status: 'ok',
              ),
            ),
          ),
        ],
      );
      await tester.pumpAndSettle();
      expect(find.text('服务目录暂无项目'), findsOneWidget);

      // Error
      final errorController = _StubThosServicesController(
        () async => throw Exception('目录加载失败'),
      );
      await _pumpPage(
        tester,
        child: const ThosServicesPage(),
        overrides: [thosServicesProvider.overrideWith(() => errorController)],
      );
      await tester.pumpAndSettle();
      expect(find.text('重试'), findsOneWidget);
      await tester.tap(find.text('重试'));
      await tester.pumpAndSettle();
      expect(errorController.refreshCalls, 1);
    });

    testWidgets(
      'filters locally by query and open-only, runs server search, and opens service WebView',
      (tester) async {
        final fakeSearch = _FakeServiceHallSearch(
          result: sdk.ServiceHallDirectory(
            services: const [
              sdk.ServiceHallService(
                name: '在学证明在线办理',
                department: '教务处',
                kind: '证明类',
                inOpenPeriod: true,
              ),
            ],
            reportedTotal: 5,
            coverage: provenance.ReadCoverage.complete,
          ),
        );
        String? openedTitle;
        String? openedUrl;
        String? openedSubtitle;

        await _pumpPage(
          tester,
          child: ThosServicesPage(
            serviceSearch: fakeSearch,
            webViewOpener: (
              context, {
              required title,
              required url,
              required subtitle,
            }) async {
              openedTitle = title;
              openedUrl = url;
              openedSubtitle = subtitle;
            },
          ),
          overrides: [
            thosServicesProvider.overrideWith(
              () => _StubThosServicesController(
                () async => const ThosServicesData(
                  items: [
                    ThosServiceData(
                      id: 'svc-1',
                      name: '在学证明在线办理',
                      department: '教务处',
                      kind: '证明类',
                      inOpenPeriod: true,
                    ),
                    ThosServiceData(
                      id: 'svc-2',
                      name: '宿舍调换申请',
                      department: '学生社区中心',
                      kind: '生活类',
                      inOpenPeriod: false,
                    ),
                  ],
                  reportedTotal: 2,
                  complete: true,
                  generatedAt: _ts,
                  source: 'live',
                  status: 'ok',
                ),
              ),
            ),
          ],
        );
        await tester.pumpAndSettle();

        expect(find.text('在学证明在线办理'), findsOneWidget);
        expect(find.text('宿舍调换申请'), findsOneWidget);
        expect(find.text('仅看当前开放办理 (1)'), findsOneWidget);

        // Toggle open-only filter
        await tester.tap(
          find.byKey(const ValueKey('thos-services-only-open-toggle')),
        );
        await tester.pumpAndSettle();
        expect(find.text('在学证明在线办理'), findsOneWidget);
        expect(find.text('宿舍调换申请'), findsNothing);

        // Toggle off open-only, then filter by query
        await tester.tap(
          find.byKey(const ValueKey('thos-services-only-open-toggle')),
        );
        await tester.pumpAndSettle();
        await tester.enterText(find.byType(EditableText), '社区');
        await tester.pumpAndSettle();
        expect(find.text('宿舍调换申请'), findsOneWidget);
        expect(find.text('在学证明在线办理'), findsNothing);

        // Query with no match
        await tester.enterText(find.byType(EditableText), '不存在的服务');
        await tester.pumpAndSettle();
        expect(find.text('没有匹配的服务'), findsOneWidget);

        // Server search
        await tester.enterText(find.byType(EditableText), '证明');
        await tester.pumpAndSettle();
        await tester.tap(
          find.byKey(const ValueKey('thos-services-server-search-button')),
        );
        await tester.pumpAndSettle();

        expect(fakeSearch.lastKeyword, '证明');
        expect(find.text('服务端检索结果：1 / 共 5 项'), findsOneWidget);
        expect(find.text('在学证明在线办理'), findsOneWidget);
        expect(
          find.byKey(const ValueKey('thos-services-clear-server-search')),
          findsOneWidget,
        );

        // Tapping service item opens WebView with matched catalog ID
        await tester.tap(find.text('办理'));
        await tester.pumpAndSettle();
        expect(openedTitle, '在学证明在线办理');
        expect(openedSubtitle, '教务处');
        expect(openedUrl, contains('serveID=svc-1'));

        // Clear server search restores local list
        await tester.tap(
          find.byKey(const ValueKey('thos-services-clear-server-search')),
        );
        await tester.pumpAndSettle();
        expect(
          find.byKey(const ValueKey('thos-services-clear-server-search')),
          findsNothing,
        );
      },
    );
  });

  group('ThosTaskListsPage', () {
    testWidgets('shows loading skeleton when all 4 categories are loading', (
      tester,
    ) async {
      final never = Completer<ThosTaskListData>();
      await _pumpPage(
        tester,
        child: const ThosTaskListsPage(),
        overrides: [
          thosCompletedProvider.overrideWith(
            () => _StubThosTaskListController('completed', () => never.future),
          ),
          thosDraftsProvider.overrideWith(
            () => _StubThosTaskListController('drafts', () => never.future),
          ),
          thosUnreadProvider.overrideWith(
            () => _StubThosTaskListController('unread', () => never.future),
          ),
          thosPhasesProvider.overrideWith(
            () => _StubThosTaskListController('phases', () => never.future),
          ),
        ],
      );

      expect(find.text('网上服务大厅 · 我的事项'), findsOneWidget);
      expect(find.byType(ThudoListSkeleton), findsOneWidget);
    });

    testWidgets(
      'renders categories, supports category filter pills, and shows category error cards',
      (tester) async {
        final unreadController = _StubThosTaskListController(
          'unread',
          () async => throw Exception('抄送列表加载失败'),
        );
        await _pumpPage(
          tester,
          child: const ThosTaskListsPage(),
          overrides: [
            thosCompletedProvider.overrideWith(
              () => _StubThosTaskListController(
                'completed',
                () async => const ThosTaskListData(
                  kind: 'completed',
                  items: [
                    ThosTaskData(
                      id: 'c-1',
                      title: '成绩单寄送已办结',
                      status: '已办结',
                      node: '归档',
                      date: '2026-12-10',
                    ),
                  ],
                  reportedTotal: 1,
                  complete: true,
                  generatedAt: _ts,
                  source: 'live',
                  status: 'ok',
                ),
              ),
            ),
            thosDraftsProvider.overrideWith(
              () => _StubThosTaskListController(
                'drafts',
                () async => const ThosTaskListData(
                  kind: 'drafts',
                  items: [
                    ThosTaskData(
                      id: 'd-1',
                      title: '出国境交流草稿',
                      status: '草稿',
                      node: '填写申请表',
                      date: '2026-12-15',
                    ),
                  ],
                  reportedTotal: 1,
                  complete: true,
                  generatedAt: _ts,
                  source: 'live',
                  status: 'ok',
                ),
              ),
            ),
            thosUnreadProvider.overrideWith(() => unreadController),
            thosPhasesProvider.overrideWith(
              () => _StubThosTaskListController(
                'phases',
                () async => _emptyTaskList('phases'),
              ),
            ),
          ],
        );
        await tester.pumpAndSettle();

        // Both non-empty categories are shown initially
        expect(find.text('成绩单寄送已办结'), findsOneWidget);
        expect(find.text('出国境交流草稿'), findsOneWidget);
        expect(
          find.byKey(const ValueKey('thos-task-section-completed')),
          findsOneWidget,
        );
        expect(
          find.byKey(const ValueKey('thos-task-section-drafts')),
          findsOneWidget,
        );
        // Error retry for unread category
        expect(find.text('重试'), findsOneWidget);
        await tester.tap(find.text('重试'));
        await tester.pump();
        expect(unreadController.refreshCalls, 1);

        // Filter to '草稿' only via filter pill
        final draftsPill = find.ancestor(
          of: find.text('草稿'),
          matching: find.byType(ThudoFilterPill),
        );
        expect(draftsPill, findsOneWidget);
        await tester.tap(draftsPill);
        await tester.pumpAndSettle();

        expect(find.text('出国境交流草稿'), findsOneWidget);
        expect(find.text('成绩单寄送已办结'), findsNothing);

        // Tap '全部' to restore both sections
        await tester.tap(find.text('全部'));
        await tester.pumpAndSettle();
        expect(find.text('成绩单寄送已办结'), findsOneWidget);
        expect(find.text('出国境交流草稿'), findsOneWidget);
      },
    );
  });
}
