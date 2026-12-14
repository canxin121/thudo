import 'dart:typed_data';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:forui/forui.dart';
import 'package:thudo/app.dart';
import 'package:thudo/core/core.dart';
import 'package:thudo/data/campus_runtime.dart';
import 'package:thudo/data/experience_preferences.dart';
import 'package:thudo/features/services/extra_campus_services_page.dart';
import 'package:thudo/features/services/peer_service_registry.dart';
import 'package:thudo/features/services/service_models.dart';
import 'package:thudo/features/services/widgets/service_state_views.dart';
import 'package:thudo/features/sports/sports_page.dart';
import 'package:thudo/src/rust/api/runtime.dart' as runtime_api;
import 'package:thudo/state/campus_auth_controller.dart';
import 'package:thudo/state/thukit_sports_controller.dart';
import 'package:thukit/read.dart' as provenance;
import 'package:thukit/sports.dart' as sdk;

final _transparentPng = Uint8List.fromList(const <int>[
  0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A,
  0x00, 0x00, 0x00, 0x0D, 0x49, 0x48, 0x44, 0x52,
  0x00, 0x00, 0x00, 0x01, 0x00, 0x00, 0x00, 0x01,
  0x08, 0x06, 0x00, 0x00, 0x00, 0x1F, 0x15, 0xC4,
  0x89, 0x00, 0x00, 0x00, 0x0A, 0x49, 0x44, 0x41,
  0x54, 0x78, 0x9C, 0x63, 0x00, 0x01, 0x00, 0x00,
  0x05, 0x00, 0x01, 0x0D, 0x0A, 0x2D, 0xB4, 0x00,
  0x00, 0x00, 0x00, 0x49, 0x45, 0x4E, 0x44, 0xAE,
  0x42, 0x60, 0x82,
]);

provenance.ReadMetadata _readMetadata() => provenance.ReadMetadata(
  source: provenance.ReadSource.live,
  freshness: provenance.CacheFreshness.notApplicable,
  observedAt: DateTime.utc(2026, 12, 13, 3),
  coverage: provenance.ReadCoverage.complete,
);

class _FakeLegacySportsGateway implements SportsGateway {
  @override
  Future<sdk.ReadResult<sdk.SportsResources>> resources({
    required String gymId,
    required String itemId,
    required String date,
  }) async {
    return sdk.ReadResult(
      data: sdk.SportsResources(
        count: 0,
        init: 1,
        phone: '13800000000',
        data: const <sdk.SportsResource>[],
      ),
      metadata: _readMetadata(),
    );
  }

  @override
  Future<sdk.ReadResult<List<sdk.SportsReservationRecord>>> records() async {
    return sdk.ReadResult(
      data: const <sdk.SportsReservationRecord>[],
      metadata: _readMetadata(),
    );
  }

  @override
  Future<sdk.SportsCaptcha> captcha() async =>
      sdk.SportsCaptcha(bytes: _transparentPng, contentType: 'image/png');

  @override
  Future<void> makeOrder(sdk.SportsSlotReference slot, String captcha) async {}

  @override
  Future<void> cancelReservation(sdk.SportsReservationReference record) async {}
}

class _FakeWave3P3Gateway
    implements CampusRuntimeGateway, P3CampusRuntimeGateway {
  String? lastSceneUuid;
  String? lastSiteUuid;
  String? lastSiteType;
  String? lastStartDate;
  String? lastEndDate;
  String? lastStartTime;
  String? lastEndTime;
  String? lastSent2faMethod;
  String? lastSubmitted2faCode;

  @override
  Future<runtime_api.SportsVenuePeriodAvailabilityResultDto>
  loadSportsVenuePeriodAvailability({
    required String sceneUuid,
    required String siteUuid,
    required String siteType,
    required String startDate,
    required String endDate,
    required String startTime,
    required String endTime,
  }) async {
    lastSceneUuid = sceneUuid;
    lastSiteUuid = siteUuid;
    lastSiteType = siteType;
    lastStartDate = startDate;
    lastEndDate = endDate;
    lastStartTime = startTime;
    lastEndTime = endTime;
    return runtime_api.SportsVenuePeriodAvailabilityResultDto(
      sceneUuid: sceneUuid,
      siteUuid: siteUuid,
      slots: const [
        runtime_api.SportsVenuePeriodSlotDto(
          currentDate: '2026-12-13',
          available: true,
          openRanges: [
            runtime_api.SportsVenueTimeRangeDto(
              startTime: '09:00',
              endTime: '11:00',
            ),
            runtime_api.SportsVenueTimeRangeDto(
              startTime: '14:00',
              endTime: '16:00',
            ),
          ],
        ),
        runtime_api.SportsVenuePeriodSlotDto(
          currentDate: '2026-12-14',
          available: false,
          openRanges: [],
        ),
      ],
      generatedAt: '2026-12-13T04:00:00Z',
      source: 'live',
      status: 'ready',
      error: null,
    );
  }

  @override
  Future<runtime_api.SportsVenueCreditResultDto> loadSportsVenueCredit({
    required int pageNum,
    required int pageSize,
  }) async {
    return runtime_api.SportsVenueCreditResultDto(
      pageNum: pageNum,
      pageSize: pageSize,
      records: const [],
      generatedAt: '2026-12-13T04:00:00Z',
      source: 'live',
      status: 'ready',
    );
  }

  @override
  Future<runtime_api.SportsVenueHistoryResultDto> loadSportsVenueHistory({
    required String year,
    required String startDate,
    required String endDate,
    required int pageNum,
    required int pageSize,
  }) async {
    return runtime_api.SportsVenueHistoryResultDto(
      year: year,
      pageNum: pageNum,
      pageSize: pageSize,
      records: const [],
      generatedAt: '2026-12-13T04:00:00Z',
      source: 'live',
      status: 'ready',
    );
  }

  @override
  Future<runtime_api.CampusRuntimeStatusDto> sendServiceSecondFactorCode({
    required String method,
  }) async {
    lastSent2faMethod = method;
    return const runtime_api.CampusRuntimeStatusDto(
      state: 'second_factor_required',
      username: '2026000001',
      secondFactorMethods: ['sms', 'totp'],
      maskedPhone: '138****0000',
      overviewAvailable: true,
      automaticRecoveryEnabled: false,
    );
  }

  @override
  Future<runtime_api.CampusRuntimeStatusDto> completeServiceSecondFactor({
    required String verificationCode,
  }) async {
    lastSubmitted2faCode = verificationCode;
    return const runtime_api.CampusRuntimeStatusDto(
      state: 'authenticated',
      username: '2026000001',
      secondFactorMethods: [],
      overviewAvailable: true,
      automaticRecoveryEnabled: false,
    );
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _FakeNetworkGlanceGateway implements HomepageGlanceRuntimeGateway {
  final List<String> requestedServices = <String>[];
  int callCount = 0;

  @override
  Future<ServiceGlanceData> loadServiceGlance(String serviceId) async {
    requestedServices.add(serviceId);
    callCount++;
    if (serviceId == 'tunet') {
      return ServiceGlanceData(
        headline: 'TUNet 在线 · 已用 12.4 GB',
        detail: 'IPv4 101.6.1.10 · 第 $callCount 次刷新',
        source: 'live',
        status: 'online',
        generatedAt: '2026-12-13T04:00:00Z',
      );
    }
    return ServiceGlanceData(
      headline: '余额 ¥48.50 · 2 台设备在线',
      detail: '已用流量 18.2 GB · 第 $callCount 次刷新',
      source: 'live',
      status: 'ready',
      generatedAt: '2026-12-13T04:00:00Z',
    );
  }
}

void main() {
  group('Wave 3A: 水木图书馆一级服务入口', () {
    test('registers extra_discover_library_account with required metadata', () {
      expect(allPeerServices, hasLength(24));
      expect(allDashboardServiceLabels, hasLength(33));

      final spec = peerServiceById['extra_discover_library_account'];
      expect(spec, isNotNull);
      expect(spec!.title, '水木图书馆');
      expect(
        spec.category == ServiceCategory.campus ||
            spec.category == ServiceCategory.academics,
        isTrue,
      );
      expect(spec.summary, contains('在借'));
      expect(spec.summary, contains('借阅历史'));
      expect(spec.summary, contains('预约书'));
      expect(spec.summary, contains('欠费'));
      expect(spec.summary, contains('馆藏检索'));

      final searchText = peerServiceSearchText(spec);
      expect(searchText, contains('水木图书馆'));
      expect(searchText, contains('馆藏检索'));
      expect(searchText, contains('借阅历史'));
      expect(searchText, contains('预约书'));
      expect(searchText, contains('图书馆欠费'));
    });

    testWidgets(
      'openPeerService launches showDiscoverLibraryAccountDialog in AlertDialog',
      (tester) async {
        await tester.binding.setSurfaceSize(const Size(1280, 900));
        addTearDown(() => tester.binding.setSurfaceSize(null));

        bool? opened;
        await tester.pumpWidget(
          ProviderScope(
            child: MaterialApp(
              theme: ThudoTheme.light(),
              home: Scaffold(
                body: Builder(
                  builder: (context) => ElevatedButton(
                    onPressed: () {
                      opened = openPeerService(
                        context,
                        'extra_discover_library_account',
                      );
                    },
                    child: const Text('打开水木图书馆'),
                  ),
                ),
              ),
            ),
          ),
        );

        await tester.tap(find.text('打开水木图书馆'));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 200));

        expect(opened, isTrue);
        expect(find.byType(DiscoverLibraryAccountDialog), findsOneWidget);
        expect(find.byType(Dialog), findsOneWidget);
      },
    );
  });

  group('Wave 3A: 体育场馆分时段余量查询', () {
    testWidgets(
      'opens centered AlertDialog and loads period availability via P3CampusRuntimeGateway',
      (tester) async {
        await tester.binding.setSurfaceSize(const Size(1280, 1000));
        addTearDown(() => tester.binding.setSurfaceSize(null));

        final fakeP3 = _FakeWave3P3Gateway();

        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              thuKitSportsGatewayProvider.overrideWith(
                (_) async => _FakeLegacySportsGateway(),
              ),
              campusRuntimeProvider.overrideWith((_) async => fakeP3),
            ],
            child: MaterialApp(
              theme: ThudoTheme.light(),
              home: SportsPage(initialDate: DateTime(2026, 12, 13)),
            ),
          ),
        );
        await tester.pumpAndSettle();

        final buttonFinder = find.byKey(
          const ValueKey('sports-period-availability-button'),
        );
        await tester.scrollUntilVisible(
          buttonFinder,
          200,
          scrollable: find
              .descendant(
                of: find.byType(ListView).first,
                matching: find.byType(Scrollable),
              )
              .first,
        );
        expect(find.text('分时段精细查询'), findsOneWidget);

        await tester.tap(buttonFinder);
        await tester.pumpAndSettle();

        expect(find.byType(ThudoDialog), findsOneWidget);
        await tester.tap(
          find.byKey(const ValueKey('sports-period-submit-button')),
        );
        await tester.pumpAndSettle();

        expect(fakeP3.lastStartDate, '2026-12-13');
        expect(fakeP3.lastEndDate, '2026-12-13');
        expect(fakeP3.lastStartTime, '08:00');
        expect(fakeP3.lastEndTime, '22:00');
        expect(find.text('2026-12-13'), findsWidgets);
        expect(find.text('09:00-11:00'), findsOneWidget);
        expect(find.text('14:00-16:00'), findsOneWidget);
        expect(find.text('暂无余量'), findsOneWidget);
      },
    );
  });

  group('Wave 3A: 分服务 2FA 弹窗触发与刷新回调', () {
    test('requiresServiceSecondFactor detects 2FA keywords accurately', () {
      expect(requiresServiceSecondFactor('requires_second_factor'), isTrue);
      expect(requiresServiceSecondFactor('需要完成二次验证后继续'), isTrue);
      expect(requiresServiceSecondFactor('请输入短信验证码'), isTrue);
      expect(requiresServiceSecondFactor('网络连接超时，请重试'), isFalse);
    });

    testWidgets(
      'ServiceErrorState shows 完成二次验证 button and invokes refresh callback on success',
      (tester) async {
        final fakeP3 = _FakeWave3P3Gateway();
        var refreshed = 0;

        await tester.pumpWidget(
          ProviderScope(
            child: MaterialApp(
              theme: ThudoTheme.light(),
              builder: (context, child) =>
                  FTheme(data: FTheme.neutral.light.desktop, platform: FPlatformVariant.macOS, child: child!),
              home: Scaffold(
                body: ServiceErrorState(
                  title: '服务需要二次验证',
                  message: '当前访问触发 second_factor 保护，请先完成二次验证',
                  serviceTitle: '综合教务',
                  gateway: fakeP3,
                  onRetry: () => refreshed++,
                ),
              ),
            ),
          ),
        );

        final twoFaButton = find.byKey(
          const ValueKey('service-second-factor-button'),
        );
        expect(twoFaButton, findsOneWidget);
        expect(find.text('完成二次验证'), findsOneWidget);

        await tester.tap(twoFaButton);
        await tester.pumpAndSettle();

        expect(find.byType(ThudoDialog), findsOneWidget);
        expect(find.textContaining('综合教务'), findsWidgets);

        await tester.enterText(find.byType(ThudoTextField), '654321');
        await tester.tap(find.text('提交验证'));
        await tester.pumpAndSettle();

        expect(fakeP3.lastSubmitted2faCode, '654321');
        expect(refreshed, 1);
      },
    );

    testWidgets(
      'ServiceErrorState hides 完成二次验证 button for ordinary errors without ProviderScope',
      (tester) async {
        await tester.pumpWidget(
          MaterialApp(
            theme: ThudoTheme.light(),
            home: const Scaffold(
              body: ServiceErrorState(
                title: '加载失败',
                message: '网络异常，请稍后再试',
              ),
            ),
          ),
        );

        expect(
          find.byKey(const ValueKey('service-second-factor-button')),
          findsNothing,
        );
      },
    );
  });

  group('Wave 3A: 校园网速览卡片 (loadNetworkGlance)', () {
    testWidgets(
      'WorkspaceNetworkGlanceCard loads and refreshes usereg & tunet glance metrics',
      (tester) async {
        final fakeGlance = _FakeNetworkGlanceGateway();

        await tester.pumpWidget(
          MaterialApp(
            theme: ThudoTheme.light(),
            home: Scaffold(
              body: Column(
                children: [
                  WorkspaceNetworkGlanceCard(
                    serviceId: 'usereg',
                    glanceGateway: fakeGlance,
                  ),
                  WorkspaceNetworkGlanceCard(
                    serviceId: 'tunet',
                    glanceGateway: fakeGlance,
                  ),
                ],
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(fakeGlance.requestedServices, containsAll(['usereg', 'tunet']));
        expect(find.text('校园网速览'), findsNWidgets(2));
        expect(find.text('余额 ¥48.50 · 2 台设备在线'), findsOneWidget);
        expect(find.text('TUNet 在线 · 已用 12.4 GB'), findsOneWidget);

        await tester.tap(find.byTooltip('刷新校园网速览').first);
        await tester.pumpAndSettle();
        expect(fakeGlance.callCount, 3);
      },
    );
  });
}
