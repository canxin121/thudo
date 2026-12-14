import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:thudo/app.dart';
import 'package:thudo/data/campus_runtime.dart';
import 'package:thudo/data/overview_repository.dart';
import 'package:thudo/data/service_catalog_repository.dart';
import 'package:thudo/features/auth/login_page.dart';
import 'package:thudo/features/overview/overview_data.dart';
import 'package:thudo/src/rust/api/campus.dart' as campus_api;
import 'package:thudo/src/rust/api/runtime.dart' as runtime_api;
import 'package:thudo/src/rust/api/service_catalog.dart' as service_catalog_api;
import 'package:thudo/state/campus_auth_controller.dart';
import 'package:thudo/state/overview_controller.dart';

class _FailThenSucceedRepository extends OverviewRepository {
  _FailThenSucceedRepository(this.success);

  final OverviewData success;
  int calls = 0;

  @override
  Future<OverviewData> load() async {
    calls += 1;
    if (calls == 1) {
      throw StateError('internal detail must stay out of the UI');
    }
    return success;
  }
}

class _AuthenticatedRuntime implements CampusRuntimeGateway {
  final _status = const runtime_api.CampusRuntimeStatusDto(
    state: 'authenticated',
    username: 'student',
    secondFactorMethods: [],
    maskedPhone: null,
    overviewAvailable: true,
    automaticRecoveryEnabled: false,
    error: null,
  );

  @override
  Future<runtime_api.CampusRuntimeStatusDto> status() async => _status;

  @override
  Future<runtime_api.CampusRuntimeStatusDto> login({
    required String username,
    required String password,
    bool? graduate,
    bool stageSelectionExplicit = false,
    bool trustDevice = false,
    bool rememberCredentials = false,
  }) async => _status;

  @override
  Future<runtime_api.CampusRuntimeStatusDto> sendSecondFactorCode({
    required String method,
  }) async => _status;

  @override
  Future<runtime_api.CampusRuntimeStatusDto> completeSecondFactor({
    required String method,
    required String verificationCode,
  }) async => _status;

  @override
  Future<campus_api.CampusOverviewFacadeDto> loadOverview({
    required String date,
  }) async => throw UnimplementedError();

  @override
  Future<CampusGradeReport> loadGrades() async => throw UnimplementedError();

  @override
  Future<runtime_api.CampusRuntimeStatusDto> logout() async =>
      const runtime_api.CampusRuntimeStatusDto(
        state: 'signed_out',
        secondFactorMethods: [],
        overviewAvailable: false,
        automaticRecoveryEnabled: false,
      );
}

class _ReauthenticationRuntime extends _AuthenticatedRuntime {
  var _statusReads = 0;

  @override
  Future<runtime_api.CampusRuntimeStatusDto> status() async {
    _statusReads += 1;
    if (_statusReads == 1) {
      return super.status();
    }
    return const runtime_api.CampusRuntimeStatusDto(
      state: 'signed_out',
      secondFactorMethods: [],
      overviewAvailable: false,
      automaticRecoveryEnabled: false,
    );
  }
}

void main() {
  testWidgets('downstream error keeps the authenticated shell retryable', (
    tester,
  ) async {
    const success = OverviewData(greeting: '重试成功');
    final repository = _FailThenSucceedRepository(success);

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          campusRuntimeProvider.overrideWith(
            (ref) async => _AuthenticatedRuntime(),
          ),
          overviewRepositoryProvider.overrideWithValue(repository),
        ],
        child: const ThudoApp(),
      ),
    );
    await tester.pumpAndSettle();

    expect(repository.calls, 1);
    expect(find.text('加载失败'), findsNothing);
    expect(find.text('暂时无法加载概览'), findsWidgets);
    expect(find.text('重试'), findsWidgets);
    expect(find.text('internal detail must stay out of the UI'), findsNothing);
    expect(find.text('数据结构'), findsNothing);

    await tester.tap(find.text('重试').first);
    await tester.pumpAndSettle();

    expect(repository.calls, 2);
    expect(find.text('加载失败'), findsNothing);
    expect(find.textContaining('重试成功'), findsOneWidget);
  });

  testWidgets('error state remains usable on a compact viewport', (
    tester,
  ) async {
    final repository = _FailThenSucceedRepository(const OverviewData());
    tester.view
      ..physicalSize = const Size(390, 844)
      ..devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          campusRuntimeProvider.overrideWith(
            (ref) async => _AuthenticatedRuntime(),
          ),
          overviewRepositoryProvider.overrideWithValue(repository),
        ],
        child: const ThudoApp(),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('重试'), findsWidgets);
    expect(tester.takeException(), isNull);
  });

  testWidgets('service actions use the root messenger context', (tester) async {
    const payload = service_catalog_api.ServiceCatalogDto(
      services: [
        service_catalog_api.ServiceCatalogEntryDto(
          id: 'registrar',
          category: 'academic',
          categoryDisplayNameKey: 'service_category.academic',
          presentation: service_catalog_api.ServicePresentationDto(
            displayName: '教务系统',
            displayNameKey: 'service.registrar.name',
            iconKey: 'school',
          ),
          availability: 'requires_service_session',
          authenticationSource: 'identity_session',
          visibleByDefault: true,
          capabilities: [
            service_catalog_api.ServiceCapabilityMetadataDto(
              key: 'read_grades',
              displayNameKey: 'service_capability.read_grades',
              access: 'read',
              authentication: 'identity_and_service_session',
            ),
          ],
        ),
      ],
    );
    final repository = ServiceCatalogRepository(
      loadBridgeCatalog: () async => payload,
    );

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          campusRuntimeProvider.overrideWith(
            (ref) async => _AuthenticatedRuntime(),
          ),
          overviewRepositoryProvider.overrideWithValue(
            const OverviewRepository(),
          ),
          serviceCatalogRepositoryProvider.overrideWithValue(repository),
        ],
        child: const ThudoApp(),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.text('服务').first);
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('教务系统'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('教务系统'));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('登录并查看'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('登录并查看'));
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'authentication action returns from the detail route to the real login page',
    (tester) async {
      const payload = service_catalog_api.ServiceCatalogDto(
        services: [
          service_catalog_api.ServiceCatalogEntryDto(
            id: 'learn',
            category: 'academic',
            categoryDisplayNameKey: 'service_category.academic',
            presentation: service_catalog_api.ServicePresentationDto(
              displayName: '网络学堂',
              displayNameKey: 'service.learn.name',
              iconKey: 'school',
            ),
            availability: 'requires_authentication',
            authenticationSource: 'identity_session',
            visibleByDefault: true,
            capabilities: [
              service_catalog_api.ServiceCapabilityMetadataDto(
                key: 'read_courses',
                displayNameKey: 'service_capability.read_courses',
                access: 'read',
                authentication: 'identity_and_service_session',
              ),
            ],
          ),
        ],
      );
      final runtime = _ReauthenticationRuntime();
      final repository = ServiceCatalogRepository(
        loadBridgeCatalog: () async => payload,
      );

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            campusRuntimeProvider.overrideWith((ref) async => runtime),
            overviewRepositoryProvider.overrideWithValue(
              const OverviewRepository(),
            ),
            serviceCatalogRepositoryProvider.overrideWithValue(repository),
          ],
          child: const ThudoApp(),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.text('服务').first);
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('网络学堂'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('网络学堂'));
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('登录'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('登录'));
      await tester.pumpAndSettle();

      expect(find.text('登录校园服务'), findsOneWidget);
      expect(find.text('使用统一身份认证账号继续'), findsOneWidget);
      expect(find.byType(LoginPage), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );
}
