import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:forui/forui.dart';
import 'package:material_ui/material_ui.dart';
import 'package:thudo/core/core.dart';
import 'package:thudo/features/thos/thos_pending.dart';
import 'package:thudo/features/thos/thos_services.dart';
import 'package:thudo/features/thos/thos_task_lists.dart';
import 'package:thudo/data/thukit_service_hall_read.dart';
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
        home: Scaffold(
          body: FTheme(
            data: FTheme.neutral.light.desktop,
            platform: FPlatformVariant.macOS,
            child: child,
          ),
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

      // Session error keeps retry UI locally without any local login prompt
      // (root auth handles session expiry / LoginPage routing globally).
      final loginController = _StubThosPendingController(
        () async => throw Exception('统一认证会话已过期，请重新登录'),
      );
      await _pumpPage(
        tester,
        child: const ThosPendingPage(),
        overrides: [thosPendingProvider.overrideWith(() => loginController)],
      );
      await tester.pumpAndSettle();

      expect(find.text('登录后查看待办'), findsNothing);
      expect(find.text('登录'), findsNothing);
      expect(find.text('重试'), findsOneWidget);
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
            thuKitServiceHallActionsProvider.overrideWith(
              (ref) async => _FakeServiceHallActions(),
            ),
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
  _registerThosPracticalTests();
}


class _FakeServiceHallActions implements ThuKitServiceHallActions {
  final List<String> collectedIds = <String>[];
  final List<String> abortedIds = <String>[];
  final List<String> deletedDraftIds = <String>[];
  final List<(String, String)> markedUnread = <(String, String)>[];
  int markAllUnreadCalls = 0;
  (String, String, int, String)? lastComment;
  sdk.ServiceHallServiceReminder? reminderToReturn;

  @override
  Future<sdk.ServiceHallTaskHistory> taskHistory({
    required String procInstId,
  }) async => sdk.ServiceHallTaskHistory(
    procInstId: procInstId,
    items: [
      const sdk.ServiceHallHistoryEntry(
        nodeName: '院系初审',
        approver: '王老师',
        time: '2026-09-01 10:00',
        opinion: '同意办理',
        result: '通过',
        state: '4',
        taskId: 't-1',
        hasAttachment: false,
      ),
    ],
  );

  @override
  Future<List<sdk.ServiceHallService>> collectedServices() async => [
    for (final id in collectedIds)
      sdk.ServiceHallService(
        id: id,
        name: '在学证明在线办理',
        department: '教务处',
        kind: 'form',
        inOpenPeriod: true,
      ),
  ];

  @override
  Future<sdk.ServiceHallFilterMetadata> filterMetadata() async =>
      sdk.ServiceHallFilterMetadata(
        units: const [sdk.ServiceHallFilterOption(id: 'u-1', name: '教务处')],
        categories: const [sdk.ServiceHallFilterOption(id: 'c-1', name: '学籍')],
        scenes: const [],
        recentSearches: const ['证明'],
      );

  @override
  Future<sdk.ServiceHallServiceReminder> serviceReminder({
    required String serviceId,
  }) async =>
      reminderToReturn ??
      sdk.ServiceHallServiceReminder(
        serviceId: serviceId,
        title: '',
        content: '',
        enabled: false,
      );

  @override
  Future<void> setServiceCollected({
    required String serviceId,
    required bool collected,
  }) async {
    collectedIds.remove(serviceId);
    if (collected) collectedIds.add(serviceId);
  }

  @override
  Future<void> abortTask({required String procInstId}) async {
    abortedIds.add(procInstId);
  }

  @override
  Future<void> deleteDraft({required String procInstId}) async {
    deletedDraftIds.add(procInstId);
  }

  @override
  Future<void> markUnreadRead({
    required String procInstId,
    required String workitemId,
  }) async {
    markedUnread.add((procInstId, workitemId));
  }

  @override
  Future<void> markAllUnreadRead() async {
    markAllUnreadCalls++;
  }

  @override
  Future<void> submitServiceComment({
    required String serviceId,
    required String procInstId,
    required int score,
    String content = '',
  }) async {
    lastComment = (serviceId, procInstId, score, content);
  }
}

void _registerThosPracticalTests() {
  testWidgets(
    'ThosServicesPage supports collecting services, favorites filter, and reminder dialog',
    (tester) async {
      final actions = _FakeServiceHallActions()
        ..reminderToReturn = const sdk.ServiceHallServiceReminder(
          serviceId: 'svc-1',
          title: '办理前须知',
          content: '请提前准备学生证照片',
          enabled: true,
        );
      String? openedUrl;
      await _pumpPage(
        tester,
        child: ThosServicesPage(
          serviceSearch: _FakeServiceHallSearch(
            result: sdk.ServiceHallDirectory(
              services: const [],
              reportedTotal: 0,
              coverage: provenance.ReadCoverage.complete,
            ),
          ),
          webViewOpener:
              (context, {required title, required url, required subtitle}) async {
                openedUrl = url;
              },
        ),
        overrides: [
          thuKitServiceHallActionsProvider.overrideWith((ref) async => actions),
          thosServicesProvider.overrideWith(
            () => _StubThosServicesController(
              () async => const ThosServicesData(
                items: [
                  ThosServiceData(
                    id: 'svc-1',
                    name: '在学证明在线办理',
                    department: '教务处',
                    kind: 'form',
                    inOpenPeriod: true,
                  ),
                ],
                reportedTotal: 1,
                complete: true,
                generatedAt: _ts,
                source: 'live',
                status: 'ready',
              ),
            ),
          ),
        ],
      );
      await tester.pumpAndSettle();

      // Toggle favorite
      await tester.tap(find.byKey(const ValueKey('thos-service-collect-svc-1')));
      await tester.pumpAndSettle();
      expect(actions.collectedIds, ['svc-1']);
      expect(find.text('我的收藏 (1)'), findsOneWidget);

      // Filter by favorites
      await tester.tap(
        find.byKey(const ValueKey('thos-services-only-collected-toggle')),
      );
      await tester.pumpAndSettle();
      expect(find.text('我的收藏：1 项'), findsOneWidget);
      expect(find.text('在学证明在线办理'), findsOneWidget);

      // Tapping 办理 shows reminder dialog before opening WebView
      await tester.tap(find.text('办理'));
      await tester.pumpAndSettle();
      expect(find.text('办理前须知'), findsOneWidget);
      expect(find.text('请提前准备学生证照片'), findsOneWidget);
      expect(openedUrl, isNull);

      await tester.tap(find.text('已知晓，继续办理'));
      await tester.pumpAndSettle();
      expect(openedUrl, contains('serveID=svc-1'));
    },
  );

  testWidgets(
    'ThosTaskListsPage loads approval history, submits rating, deletes draft, and marks unread read',
    (tester) async {
      final actions = _FakeServiceHallActions();
      await _pumpPage(
        tester,
        child: const ThosTaskListsPage(),
        overrides: [
          thuKitServiceHallActionsProvider.overrideWith((ref) async => actions),
          thosCompletedProvider.overrideWith(
            () => _StubThosTaskListController(
              'completed',
              () async => const ThosTaskListData(
                kind: 'completed',
                items: [
                  ThosTaskData(
                    id: 'completed:0',
                    title: '外语课程免修申请',
                    status: '办理成功',
                    node: '结束',
                    date: '2026-09-01',
                    procInstId: 'proc-100',
                    serviceId: 'srv-100',
                  ),
                ],
                reportedTotal: 1,
                complete: true,
                generatedAt: _ts,
                source: 'live',
                status: 'ready',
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
                    id: 'drafts:0',
                    title: '出境申请草稿',
                    status: '草稿',
                    node: '',
                    date: '2026-09-02',
                    procInstId: 'draft-200',
                  ),
                ],
                reportedTotal: 1,
                complete: true,
                generatedAt: _ts,
                source: 'live',
                status: 'ready',
              ),
            ),
          ),
          thosUnreadProvider.overrideWith(
            () => _StubThosTaskListController(
              'unread',
              () async => const ThosTaskListData(
                kind: 'unread',
                items: [
                  ThosTaskData(
                    id: 'unread:0',
                    title: '奖学金通知抄送',
                    status: '未阅',
                    node: '抄送',
                    date: '2026-09-03',
                    procInstId: 'proc-300',
                    workitemId: 'wi-300',
                  ),
                ],
                reportedTotal: 1,
                complete: true,
                generatedAt: _ts,
                source: 'live',
                status: 'ready',
              ),
            ),
          ),
          thosPhasesProvider.overrideWith(
            () => _StubThosTaskListController(
              'phases',
              () async => _emptyTaskList('phases'),
            ),
          ),
        ],
      );
      await tester.pumpAndSettle();

      // Expand completed task -> loads approval history timeline + rate button
      await tester.tap(find.text('外语课程免修申请'));
      await tester.pumpAndSettle();
      expect(find.text('院系初审'), findsOneWidget);
      expect(find.textContaining('王老师'), findsOneWidget);
      expect(find.textContaining('同意办理'), findsOneWidget);

      // Submit 5-star rating
      await tester.tap(find.byKey(const ValueKey('thos-task-rate-proc-100')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('thos-rating-submit-button')));
      await tester.pumpAndSettle();
      expect(actions.lastComment, ('srv-100', 'proc-100', 5, ''));

      // Mark all unread read
      await tester.tap(find.byKey(const ValueKey('thos-unread-mark-all')));
      await tester.pumpAndSettle();
      expect(actions.markAllUnreadCalls, 1);

      // Delete draft
      await tester.tap(find.text('出境申请草稿'));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('thos-draft-delete-draft-200')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('删除'));
      await tester.pumpAndSettle();
      expect(actions.deletedDraftIds, ['draft-200']);
    },
  );

  testWidgets(
    'ThosPendingPage supports aborting an active application',
    (tester) async {
      final actions = _FakeServiceHallActions();
      await _pumpPage(
        tester,
        child: const ThosPendingPage(),
        overrides: [
          thuKitServiceHallActionsProvider.overrideWith((ref) async => actions),
          thosPendingProvider.overrideWith(
            () => _StubThosPendingController(
              () async => const ThosPendingData(
                items: [
                  ThosTaskData(
                    id: 'pending:0',
                    title: '校外住宿申请',
                    status: '正在办理',
                    node: '辅导员审核',
                    date: '2026-09-04',
                    procInstId: 'proc-400',
                  ),
                ],
                reportedTodoCount: 1,
                complete: true,
                generatedAt: _ts,
                source: 'live',
                status: 'ready',
              ),
            ),
          ),
        ],
      );
      await tester.pumpAndSettle();

      await tester.tap(find.text('校外住宿申请'));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('thos-pending-abort-proc-400')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('确认撤回'));
      await tester.pumpAndSettle();
      expect(actions.abortedIds, ['proc-400']);
    },
  );

  testWidgets(
    'ThosServicesPage translates guide and integration kinds',
    (tester) async {
      await _pumpPage(
        tester,
        child: const ThosServicesPage(),
        overrides: [
          thosServicesProvider.overrideWith(
            () => _StubThosServicesController(
              () async => const ThosServicesData(
                items: [
                  ThosServiceData(
                    id: 'svc-g',
                    name: '办事指南服务',
                    department: '教务处',
                    kind: 'guide',
                    inOpenPeriod: true,
                  ),
                  ThosServiceData(
                    id: 'svc-i',
                    name: '综合服务项目',
                    department: '信息办',
                    kind: 'integration',
                    inOpenPeriod: true,
                  ),
                ],
                reportedTotal: 2,
                complete: true,
                generatedAt: _ts,
                source: 'live',
                status: 'ready',
              ),
            ),
          ),
        ],
      );
      await tester.pumpAndSettle();

      expect(find.text('办事指南'), findsOneWidget);
      expect(find.text('综合服务'), findsOneWidget);
    },
  );

  testWidgets(
    'ThosTaskListsPage validates comment byte length and control chars before submitting rating',
    (tester) async {
      final actions = _FakeServiceHallActions();
      await _pumpPage(
        tester,
        child: const ThosTaskListsPage(),
        overrides: [
          thuKitServiceHallActionsProvider.overrideWith((ref) async => actions),
          thosCompletedProvider.overrideWith(
            () => _StubThosTaskListController(
              'completed',
              () async => const ThosTaskListData(
                kind: 'completed',
                items: [
                  ThosTaskData(
                    id: 'proc-100',
                    title: '外语课程免修申请',
                    status: '办理成功',
                    node: '结束',
                    date: '2026-09-01',
                    procInstId: 'proc-100',
                    serviceId: 'srv-100',
                  ),
                ],
                reportedTotal: 1,
                complete: true,
                generatedAt: _ts,
                source: 'live',
                status: 'ready',
              ),
            ),
          ),
          thosDraftsProvider.overrideWith(
            () => _StubThosTaskListController('drafts', () async => _emptyTaskList('drafts')),
          ),
          thosUnreadProvider.overrideWith(
            () => _StubThosTaskListController('unread', () async => _emptyTaskList('unread')),
          ),
          thosPhasesProvider.overrideWith(
            () => _StubThosTaskListController('phases', () async => _emptyTaskList('phases')),
          ),
        ],
      );
      await tester.pumpAndSettle();

      await tester.tap(find.text('外语课程免修申请'));
      await tester.pumpAndSettle();
      expect(find.text('流程号 proc-100'), findsOneWidget);

      await tester.tap(find.byKey(const ValueKey('thos-task-rate-proc-100')));
      await tester.pumpAndSettle();

      // Control character rejected
      await tester.enterText(
        find.byKey(const ValueKey('thos-rating-comment-field')),
        'bad\u0007text',
      );
      await tester.tap(find.byKey(const ValueKey('thos-rating-submit-button')));
      await tester.pumpAndSettle();
      expect(find.text('评价内容包含不支持的控制字符'), findsOneWidget);
      expect(actions.lastComment, isNull);

      // Over 2000 UTF-8 bytes rejected
      await tester.enterText(
        find.byKey(const ValueKey('thos-rating-comment-field')),
        '字' * 700,
      );
      await tester.tap(find.byKey(const ValueKey('thos-rating-submit-button')));
      await tester.pumpAndSettle();
      expect(find.text('评价内容不能超过 2000 字节'), findsOneWidget);
      expect(actions.lastComment, isNull);
    },
  );
}
