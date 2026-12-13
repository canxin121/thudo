import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:forui/forui.dart';
import 'package:thudo/core/core.dart';
import 'package:thudo/data/campus_runtime.dart';
import 'package:thudo/features/thos/thos_pending.dart';
import 'package:thudo/features/thos/thos_services.dart';
import 'package:thudo/state/campus_auth_controller.dart';
import 'package:thudo/state/thos_controller.dart';
import 'package:thudo/state/thukit_thos_controller.dart';
import 'package:thukit/read.dart' as provenance;
import 'package:thukit/service_hall.dart' as sdk;

class _Gateway implements CampusRuntimeGateway, ThosRuntimeGateway {
  int reads = 0;
  final List<bool> refreshes = [];
  ThosServices value = _services();

  @override
  Future<ThosServices> loadThosServices({bool forceRefresh = false}) async {
    reads++;
    refreshes.add(forceRefresh);
    return value;
  }

  @override
  Future<ThosPending> loadThosPending({bool forceRefresh = false}) async =>
      const ThosPending(
        items: [],
        reportedTodoCount: 0,
        complete: true,
        generatedAt: '2026-09-23T06:00:00Z',
        source: 'live',
        status: 'ready',
        error: null,
      );

  @override
  dynamic noSuchMethod(Invocation invocation) =>
      throw StateError('Unexpected gateway call: ${invocation.memberName}');
}

ThosServices _services({bool complete = true, String? error}) => ThosServices(
  items: const [
    ThosService(
      id: 'fixture-a',
      name: '在读证明申请',
      department: '教务处',
      kind: 'form',
      inOpenPeriod: true,
    ),
    ThosService(
      id: 'fixture-b',
      name: '会议场地申请',
      department: '综合办公室',
      kind: 'group',
      inOpenPeriod: false,
    ),
  ],
  reportedTotal: 2,
  complete: complete,
  generatedAt: '2026-09-23T06:00:00Z',
  source: 'live',
  status: complete ? 'ready' : 'partial',
  error: error,
);

Widget _host(_Gateway gateway, [Widget child = const ThosServicesPage()]) =>
    ProviderScope(
      overrides: [campusRuntimeProvider.overrideWith((ref) async => gateway)],
      child: MaterialApp(
        theme: ThudoTheme.light(),
        home: FTheme(
          data: FTheme.neutral.light.desktop,
          platform: .macOS,
          child: child,
        ),
      ),
    );

void main() {
  testWidgets('THOS pending page opens the online service catalogue', (
    tester,
  ) async {
    final gateway = _Gateway();
    await tester.pumpWidget(_host(gateway, const ThosPendingPage()));
    await tester.pumpAndSettle();
    await tester.tap(find.text('服务目录'));
    await tester.pumpAndSettle();
    expect(find.text('网上服务大厅 · 服务目录'), findsOneWidget);
    expect(find.text('在读证明申请'), findsOneWidget);
    expect(gateway.reads, 1);
  });

  testWidgets('THOS catalogue entry remains reachable on a narrow screen', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(320, 640);
    tester.view.devicePixelRatio = 1;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });
    await tester.pumpWidget(_host(_Gateway(), const ThosPendingPage()));
    await tester.pumpAndSettle();
    expect(find.text('服务目录'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'THOS service catalogue shows server rows, local search and refresh',
    (tester) async {
      final gateway = _Gateway();
      await tester.pumpWidget(_host(gateway));
      await tester.pumpAndSettle();
      expect(find.text('在读证明申请'), findsOneWidget);
      expect(find.text('会议场地申请'), findsOneWidget);
      expect(gateway.refreshes, [false]);

      await tester.enterText(find.byType(TextField), '教务');
      await tester.pumpAndSettle();
      expect(find.text('在读证明申请'), findsOneWidget);
      expect(find.text('会议场地申请'), findsNothing);

      await tester.tap(find.byTooltip('刷新服务目录'));
      await tester.pumpAndSettle();
      expect(gateway.refreshes, [false, true]);
    },
  );

  test(
    'THOS service catalogue bridge rejects false completeness and bad identity',
    () {
      expect(
        () => validateThosServices(_services(complete: false)),
        throwsStateError,
      );
      expect(
        () => validateThosServices(
          ThosServices(
            items: [_services().items.first, _services().items.first],
            reportedTotal: 2,
            complete: true,
            generatedAt: '2026-09-23T06:00:00Z',
            source: 'live',
            status: 'ready',
            error: null,
          ),
        ),
        throwsStateError,
      );
    },
  );


  testWidgets(
    'THOS services wires ServiceHallClient.searchServices and serviceWebViewUrl',
    (tester) async {
      final gateway = _Gateway();
      final search = _FakeServiceHallSearch();
      final openedUrls = <String>[];
      await tester.pumpWidget(
        _host(
          gateway,
          ThosServicesPage(
            serviceSearch: search,
            webViewOpener: (
              context, {
              required String title,
              required String url,
              required String subtitle,
            }) async {
              openedUrls.add(url);
            },
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.enterText(find.byType(TextField), '在读');
      await tester.tap(
        find.byKey(const ValueKey('thos-services-server-search-button')),
      );
      await tester.pumpAndSettle();

      expect(search.searchCalls, [(keyword: '在读', openOnly: false)]);
      expect(find.textContaining('服务端检索结果：1'), findsOneWidget);
      expect(find.text('在读证明申请'), findsOneWidget);

      await tester.tap(find.text('办理').first);
      await tester.pumpAndSettle();
      expect(search.webViewUrlCalls, ['fixture-a']);
      expect(
        openedUrls,
        ['https://thos.tsinghua.edu.cn/fp/view?m=fp#from=hall&serveID=fixture-a'],
      );

      await tester.tap(
        find.byKey(const ValueKey('thos-services-clear-server-search')),
      );
      await tester.pumpAndSettle();
      expect(find.textContaining('服务端检索结果'), findsNothing);
    },
  );
}


class _FakeServiceHallSearch implements ThuKitServiceHallSearch {
  final List<({String? keyword, bool openOnly})> searchCalls = [];
  final List<String> webViewUrlCalls = [];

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
    searchCalls.add((keyword: keyword, openOnly: openOnly));
    return provenance.ReadResult(
      data: sdk.ServiceHallDirectory(
        services: const [
          sdk.ServiceHallService(
            name: '在读证明申请',
            department: '教务处',
            kind: 'form',
            inOpenPeriod: true,
          ),
        ],
        reportedTotal: 1,
        coverage: provenance.ReadCoverage.complete,
      ),
      metadata: provenance.ReadMetadata(
        source: provenance.ReadSource.live,
        freshness: provenance.CacheFreshness.fresh,
        coverage: provenance.ReadCoverage.complete,
        observedAt: DateTime.utc(2026, 9, 23, 6),
      ),
    );
  }

  @override
  Future<String> serviceWebViewUrl(String serviceId) async {
    webViewUrlCalls.add(serviceId);
    return 'https://thos.tsinghua.edu.cn/fp/view?m=fp#from=hall&serveID=$serviceId';
  }
}
