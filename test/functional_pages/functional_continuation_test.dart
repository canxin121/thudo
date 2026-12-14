import 'dart:io';
import 'dart:ui' as ui;

import 'package:forui/forui.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:thudo/app.dart';
import 'package:thudo/core/core.dart';
import 'package:thudo/data/campus_runtime.dart';
import 'package:thudo/features/auth/login_page.dart';
import 'package:thudo/features/services/service_detail_page.dart';
import 'package:thudo/features/services/service_models.dart';
import 'package:thudo/features/services/service_workspace_page.dart';
import 'package:thudo/features/services/widgets/service_action_views.dart';
import 'package:thudo/features/services/widgets/service_card.dart';
import 'package:thudo/state/campus_auth_controller.dart';

import 'functional_pages_test.dart' show FixtureGateway;

class _CompletionGateway extends FixtureGateway {
  _CompletionGateway(super.service);
  String account = 'fixture-user';
  @override
  Future<CampusRuntimeStatus> status() async {
    final result = await super.status();
    return CampusRuntimeStatus(
      state: result.state,
      username: account,
      secondFactorMethods: result.secondFactorMethods,
      overviewAvailable: result.state == 'authenticated',
      automaticRecoveryEnabled: result.automaticRecoveryEnabled,
    );
  }

  @override
  Future<LibraryAreaTree> loadLibraryAreaTree() async {
    hit('areas');
    return LibraryAreaTree(
      areas: [
        for (final i in [351, 352])
          LibraryArea(
            id: BigInt.from(i),
            name: i == 351 ? '北馆 A 区' : '北馆 B 区',
            childAreas: [],
          ),
      ],
    );
  }

  @override
  Future<LibraryDaySegments> loadLibraryDaySegments({
    required BigInt sectionId,
  }) async {
    hit('segments');
    return LibraryDaySegments(
      segments: [
        LibraryDaySegment(
          id: sectionId + BigInt.from(9000 + calls['segments']!),
          day: '2026-09-18',
          startTime: '08:00',
          endTime: '22:00',
        ),
      ],
    );
  }

  @override
  Future<LibrarySocketStatuses> loadLibrarySocketStatus({
    required BigInt sectionId,
  }) async {
    hit('sockets');
    return LibrarySocketStatuses(
      records: [
        LibrarySocketStatusRecord(
          seatId: BigInt.from(7),
          status: LibrarySocketState.available,
        ),
      ],
    );
  }
}

Future<ProviderContainer> _open(
  WidgetTester tester,
  _CompletionGateway gateway, {
  Size size = const Size(1280, 900),
  GlobalKey? screenshot,
}) async {
  tester.view.devicePixelRatio = 1;
  tester.view.physicalSize = size;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  await tester.pumpWidget(
    ProviderScope(
      overrides: [campusRuntimeProvider.overrideWith((ref) async => gateway)],
      child: RepaintBoundary(key: screenshot, child: const ThudoApp()),
    ),
  );
  await tester.pumpAndSettle();
  final container = ProviderScope.containerOf(
    tester.element(find.byType(ThudoApp)),
  );
  // The home page shows only the user's pinned services, so a fixture for an
  // unpinned service is reached through the complete service catalog.
  if (find.byType(ServiceCard).evaluate().isEmpty) {
    await tester.tap(find.text('全部服务'));
    await tester.pumpAndSettle();
  }
  final card = find.byType(ServiceCard).first;
  await tester.ensureVisible(card);
  await tester.tap(card);
  await tester.pumpAndSettle();
  return container;
}

ServiceItem _service(
  List<String> capabilities, {
  ServiceStatus status = ServiceStatus.available,
  String? availability,
}) => ServiceItem(
  id: 'campus_card',
  title: '校园卡',
  category: ServiceCategory.campus,
  status: status,
  availability: availability ?? status.name,
  capabilities: capabilities,
);

Future<void> _loadPreviewFonts(WidgetTester tester) async {
  await tester.runAsync(() async {
    final flutterRoot = Platform.environment['FLUTTER_ROOT'];
    final iconCandidates = [
      '/opt/homebrew/share/flutter/bin/cache/artifacts/material_fonts/MaterialIcons-Regular.otf',
      if (flutterRoot != null && flutterRoot.isNotEmpty)
        '$flutterRoot/bin/cache/artifacts/material_fonts/MaterialIcons-Regular.otf',
      '/home/canxin/.local/flutter/bin/cache/artifacts/material_fonts/MaterialIcons-Regular.otf',
    ];
    for (final path in iconCandidates) {
      final file = File(path);
      if (await file.exists()) {
        final materialIcons = await file.readAsBytes();
        final iconFont = FontLoader('MaterialIcons')
          ..addFont(Future.value(ByteData.sublistView(materialIcons)));
        await iconFont.load();
        break;
      }
    }
    const textCandidates = [
      '/System/Library/Fonts/STHeiti Light.ttc',
      '/usr/share/fonts/opentype/noto/NotoSansCJK-Regular.ttc',
      '/usr/share/fonts/truetype/dejavu/DejaVuSans.ttf',
    ];
    for (final path in textCandidates) {
      final file = File(path);
      if (await file.exists()) {
        final textBytes = await file.readAsBytes();
        for (final family in [
          'Ahem',
          'Roboto',
          'SF Pro Display',
          'PingFang SC',
        ]) {
          final loader = FontLoader(family)
            ..addFont(Future.value(ByteData.sublistView(textBytes)));
          await loader.load();
        }
        break;
      }
    }
  });
}

void main() {
  const widgetsChannel = MethodChannel('widgets_kit/updates');

  setUpAll(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(widgetsChannel, (_) async => null);
  });

  tearDownAll(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(widgetsChannel, null);
  });
  testWidgets(
    'completion same-account status refresh keeps current feature without reloading data',
    (tester) async {
      final gateway = _CompletionGateway('campus_card');
      final container = await _open(tester, gateway);
      container.invalidate(campusAuthProvider);
      await tester.pumpAndSettle();
      expect(find.byType(ServiceWorkspacePage), findsOneWidget);
      expect(gateway.calls['card'], 1);
    },
  );

  testWidgets(
    'completion campus card feature presents status and validity context in its hero',
    (tester) async {
      await _loadPreviewFonts(tester);
      final gateway = _CompletionGateway('campus_card');
      final screenshot = GlobalKey();
      await _open(
        tester,
        gateway,
        size: const Size(390, 844),
        screenshot: screenshot,
      );

      expect(find.text('正常'), findsWidgets);
      expect(find.textContaining('有效期至'), findsOneWidget);
      expect(find.text('开卡日期'), findsOneWidget);
      expect(tester.takeException(), isNull);

      final boundary =
          screenshot.currentContext!.findRenderObject()!
              as RenderRepaintBoundary;
      await tester.runAsync(() async {
        final image = await boundary.toImage(pixelRatio: 1);
        final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
        final directory = Directory(
          '.local/flutter-functional-pages-20260918/previews',
        )..createSync(recursive: true);
        File(
          '${directory.path}/card-compact-phone-domain.png',
        ).writeAsBytesSync(bytes!.buffer.asUint8List());
        image.dispose();
      });
    },
  );

  testWidgets(
    'completion cancelling service verification never auto-sends or replays authentication',
    (tester) async {
      final gateway = _CompletionGateway('campus_card')
        ..availability = 'requires_service_session'
        ..requireVerification = true;
      await _open(tester, gateway);
      await tester.tap(find.byKey(const ValueKey('workspace-connect')));
      await tester.pumpAndSettle();
      expect(find.text('完成二次验证'), findsOneWidget);
      await tester.tap(find.byType(FHeaderAction).first);
      await tester.pumpAndSettle();
      expect(find.byType(ServiceWorkspacePage), findsOneWidget);
      expect(gateway.calls['connect'], 1);
      expect(gateway.calls['send-code'], isNull);
      expect(gateway.calls['verify-code'], isNull);
      expect(gateway.calls['card'], isNull);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'completion final desktop and compact-phone layouts render actual feature controls',
    (tester) async {
      await _loadPreviewFonts(tester);
      for (final target in [
        ('learn', const Size(1280, 900), 'courses-desktop-final'),
        ('campus_card', const Size(320, 640), 'card-compact-phone-final'),
        ('library', const Size(390, 844), 'library-phone-final'),
      ]) {
        await tester.pumpWidget(const SizedBox.shrink());
        await tester.pumpAndSettle();
        final key = GlobalKey();
        final gateway = _CompletionGateway(target.$1);
        await _open(tester, gateway, size: target.$2, screenshot: key);
        if (target.$1 == 'library') {
          final refresh = find.byKey(const ValueKey('library-seat-refresh'));
          await tester.ensureVisible(refresh);
          await tester.tap(refresh);
          await tester.pumpAndSettle();
          expect(find.text('北馆 307 号座位'), findsOneWidget);
        }
        expect(find.byType(ServiceDetailPage), findsNothing);
        expect(find.byType(AlertDialog), findsNothing);
        expect(tester.takeException(), isNull);
        final boundary =
            key.currentContext!.findRenderObject()! as RenderRepaintBoundary;
        await tester.runAsync(() async {
          final image = await boundary.toImage(pixelRatio: 1);
          final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
          final folder = Directory(
            '.local/flutter-functional-pages-20260918/previews',
          )..createSync(recursive: true);
          File(
            '${folder.path}/${target.$3}.png',
          ).writeAsBytesSync(bytes!.buffer.asUint8List());
          image.dispose();
        });
      }
    },
  );

  testWidgets(
    'completion default destination selects an advertised working feature',
    (tester) async {
      final mounted = <String>[];
      List<String> advertised = const [];
      await tester.pumpWidget(
        MaterialApp(
          home: ServiceWorkspacePage(
            serviceId: 'campus_card',
            loadCatalog: () async => [
              _service(['read_card_transactions']),
            ],
            connect: (_) async {},
            buildFeature: (_, service, feature, _, _) {
              mounted.add(feature.key);
              advertised = service.capabilities;
              return Text('actual ${feature.key}');
            },
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(mounted, ['read_card_balance']);
      expect(advertised, ['read_card_transactions']);
      expect(find.text('actual read_card_balance'), findsOneWidget);
    },
  );

  testWidgets(
    'completion cache-backed catalog mounts the reader without an eager handoff',
    (tester) async {
      var connectCalls = 0;
      var reads = 0;
      await tester.pumpWidget(
        MaterialApp(
          home: ServiceWorkspacePage(
            serviceId: 'campus_card',
            loadCatalog: () async => [
              _service(
                ['read_card_transactions'],
                status: ServiceStatus.degraded,
                availability: 'degraded',
              ),
            ],
            connect: (_) async => connectCalls++,
            buildFeature: (_, _, feature, _, _) {
              reads++;
              return Text('cache reader ${feature.key}');
            },
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(reads, 1);
      expect(connectCalls, 0);
      expect(find.text('cache reader read_card_balance'), findsOneWidget);
      expect(find.byKey(const ValueKey('workspace-connect')), findsNothing);
    },
  );

  testWidgets(
    'completion foreground return re-reads the selected feature through Rust gateway',
    (tester) async {
      var reads = 0;
      await tester.pumpWidget(
        MaterialApp(
          home: ServiceWorkspacePage(
            serviceId: 'campus_card',
            loadCatalog: () async => [
              _service(['read_card_transactions']),
            ],
            connect: (_) async {},
            // The reader is a real Rust-backed read component, so a foreground
            // return is an in-place refresh of the retained reader rather than
            // a remount: no second read component is created.
            buildFeature: (context, _, feature, _, _) => ServiceActionDialog<int>(
              title: '流水 ${feature.key}',
              load: () async {
                reads++;
                return reads;
              },
              contentBuilder: (context, value) => Text('rows $value'),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(reads, 1);
      expect(find.text('rows 1'), findsOneWidget);

      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pumpAndSettle();

      expect(reads, 2);
      expect(find.text('rows 2'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'completion explicit unavailable destination never silently switches feature',
    (tester) async {
      var reads = 0;
      await tester.pumpWidget(
        MaterialApp(
          home: ServiceWorkspacePage(
            serviceId: 'learn',
            initialFeature: 'read_courses',
            loadCatalog: () async => const [
              ServiceItem(
                id: 'learn',
                title: '网络学堂',
                category: ServiceCategory.academics,
                status: ServiceStatus.available,
                availability: 'available',
                capabilities: ['read_announcements'],
              ),
            ],
            connect: (_) async {},
            buildFeature: (_, _, _, _, _) {
              reads++;
              return const Text('unexpected');
            },
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(reads, 0);
      expect(find.text('当前账户未开放我的课程'), findsOneWidget);
    },
  );

  testWidgets(
    'completion catalog uncertainty removes actionable stale feature until explicit retry',
    (tester) async {
      var loads = 0;
      var reads = 0;
      late VoidCallback changed;
      await tester.pumpWidget(
        MaterialApp(
          home: ServiceWorkspacePage(
            serviceId: 'campus_card',
            loadCatalog: () async {
              loads++;
              if (loads == 2) throw StateError('synthetic catalog failure');
              return [
                _service(['read_card_balance']),
              ];
            },
            connect: (_) async {},
            buildFeature: (_, _, _, _, callback) {
              changed = callback;
              reads++;
              return const Text('live card screen');
            },
          ),
        ),
      );
      await tester.pumpAndSettle();
      changed();
      await tester.pumpAndSettle();
      expect(find.text('live card screen'), findsNothing);
      expect(find.textContaining('无法确认服务状态'), findsOneWidget);
      expect(reads, 1);
      expect(loads, 2);
      await tester.tap(find.text('重试').first);
      await tester.pumpAndSettle();
      expect(find.text('live card screen'), findsOneWidget);
      expect(reads, 2);
    },
  );

  testWidgets(
    'completion logout closes pushed feature instead of hiding login underneath it',
    (tester) async {
      final gateway = _CompletionGateway('campus_card');
      final container = await _open(tester, gateway);
      expect(find.byType(ServiceWorkspacePage), findsOneWidget);
      await container.read(campusAuthProvider.notifier).logout();
      await tester.pumpAndSettle();
      expect(find.byType(ServiceWorkspacePage), findsNothing);
      expect(find.byType(LoginPage), findsOneWidget);
      expect(gateway.calls['logout'], 1);
      expect(gateway.calls['card'], 1);
    },
  );

  testWidgets(
    'completion account change disposes old feature without extra old-account requests',
    (tester) async {
      final gateway = _CompletionGateway('campus_card');
      final container = await _open(tester, gateway);
      gateway.account = 'fixture-other-user';
      container.invalidate(campusAuthProvider);
      await tester.pumpAndSettle();
      expect(find.byType(ServiceWorkspacePage), findsNothing);
      expect(gateway.calls['card'], 1);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'completion switching library area and refreshing segments keeps current returned selection',
    (tester) async {
      final gateway = _CompletionGateway('library');
      await _open(tester, gateway, size: const Size(390, 844));
      // The seat reader follows its returned directory: the first verified
      // area and its first segment are read without a query click.
      expect(gateway.calls['seats'], 1);
      expect(gateway.queriedArea, BigInt.from(351));
      // Expand filters to switch the returned seat section and refresh seats.
      await tester.tap(find.byKey(const ValueKey('library-filter-toggle')));
      await tester.pumpAndSettle();
      final areaSelector = find.byWidgetPredicate(
        (w) => w is ThudoSelect && w.label == '座位分区',
      );
      await tester.tap(areaSelector);
      await tester.pumpAndSettle();
      await tester.tap(find.text('北馆 B 区').last);
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(gateway.calls['seats'], 2);
      expect(gateway.queriedArea, BigInt.from(352));
      final refresh = find.byKey(const ValueKey('library-seat-refresh'));
      await tester.ensureVisible(refresh);
      await tester.tap(refresh);
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(gateway.queriedArea, BigInt.from(352));
      expect(gateway.calls['seats'], 3);
      expect(find.byType(AlertDialog), findsNothing);
    },
  );

  for (final entry in [
    ('registrar', 'read_exams', ['grades', 'exams']),
    ('electricity', 'read_electricity_history', [
      'electricity',
      'electricity-history',
    ]),
    ('campus_card', 'read_card_transactions', ['card', 'transactions']),
    ('usereg', 'read_network_balance', [
      'devices',
      'network-balance',
      'network-account',
    ]),
  ]) {
    testWidgets(
      'completion consolidated ${entry.$1} loads advertised sections in one page without tabs',
      (tester) async {
        final gateway = _CompletionGateway(entry.$1);
        await _open(tester, gateway);
        expect(find.byKey(ValueKey('workspace-tab-${entry.$2}')), findsNothing);
        for (final callKey in entry.$3) {
          expect(gateway.calls[callKey], 1, reason: '${entry.$1}/$callKey');
        }
        expect(find.byType(ServiceDetailPage), findsNothing);
        expect(find.byType(AlertDialog), findsNothing);
        expect(tester.takeException(), isNull);
      },
    );
  }
}
