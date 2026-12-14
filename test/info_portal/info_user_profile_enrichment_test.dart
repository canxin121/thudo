import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:forui/forui.dart';
import 'package:material_ui/material_ui.dart';
import 'package:thudo/core/core.dart';
import 'package:thudo/data/campus_runtime.dart';
import 'package:thudo/features/auth/account_management_panel.dart';
import 'package:thudo/features/auth/usereg_login_page.dart';
import 'package:thudo/features/info_portal/info_department_page.dart';
import 'package:thudo/features/info_portal/info_service_hall_page.dart';
import 'package:thudo/features/info_portal/info_workbench_page.dart';
import 'package:thudo/state/app_settings_controller.dart';
import 'package:thudo/state/campus_account_sessions.dart';
import 'package:thudo/state/campus_auth_controller.dart';
import 'package:thudo/state/thukit_info_portal_controller.dart';
import 'package:thukit/info_portal.dart' hide InfoServiceHallPage;

// 1x1 transparent PNG (67 bytes)
const _kValidPngBase64 =
    'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mNkYAAAAAYAAjCB0C8AAAAASUVORK5CYII=';

class _ProfileEnrichmentGateway implements ThuKitInfoPortalGateway {
  _ProfileEnrichmentGateway(this._profile);

  final InfoUserProfile _profile;

  Future<InfoUserProfile> userProfile() async => _profile;

  @override
  Future<InfoWorkbenchSummary> workbenchSummary() async =>
      InfoWorkbenchSummary(
        calendar: null,
        lastLoginTime: null,
        totalTodoCount: 0,
        unreadMessageCount: 0,
        todoGroups: const <InfoWorkbenchTodoGroup>[],
        deadlines: const <InfoWorkbenchDeadline>[],
        recentUnreadMessages: const <InfoPortalMessage>[],
      );

  @override
  Future<InfoWorkbenchApps> workbenchApps() async => InfoWorkbenchApps(
    frequent: const <InfoWorkbenchApp>[],
    favorite: const <InfoWorkbenchApp>[],
  );

  Future<List<InfoFavoriteDepartment>> favoriteDepartments() async =>
      const <InfoFavoriteDepartment>[];

  @override
  dynamic noSuchMethod(Invocation invocation) => throw UnimplementedError();
}

Widget _wrapTestApp(Widget child, InfoUserProfile profile) {
  final gateway = _ProfileEnrichmentGateway(profile);
  return ProviderScope(
    overrides: [
      thuKitInfoPortalProvider.overrideWith((ref) async => gateway),
      infoUserProfileProvider.overrideWith((ref) async => profile),
      infoWorkbenchSummaryProvider.overrideWith(
        (ref) async => gateway.workbenchSummary(),
      ),
      infoWorkbenchAppsProvider.overrideWith(
        (ref) async => gateway.workbenchApps(),
      ),
    ],
    child: MaterialApp(
      theme: ThudoTheme.light(),
      home: FTheme(
        data: FTheme.neutral.light.desktop,
        platform: FPlatformVariant.macOS,
        child: FToaster(child: Scaffold(body: child)),
      ),
    ),
  );
}

void main() {
  test('InfoUserProfile.fromJson parses enriched fields and helpers', () {
    final profile = InfoUserProfile.fromJson(<String, dynamic>{
      'user_id': '2024210002',
      'name': '李四',
      'unit_code': '400',
      'unit_name': '软件学院',
      'identity_type': '硕士研究生',
      'email': 'lisi24@mails.tsinghua.edu.cn',
      'username': 'lisi24',
      'avatar_base64': _kValidPngBase64,
      'avatar_content_type': 'image/png',
      'academic_stage': 'graduate',
      'masked_phone': '139****5678',
      'en_name': 'Si Li',
      'major': '软件工程',
      'enrollment_ym': '202409',
      'campus': '校本部',
      'raw_fields': <String, dynamic>{'ryh': '2024210002'},
    });

    expect(profile.userId, '2024210002');
    expect(profile.username, 'lisi24');
    expect(profile.avatarContentType, 'image/png');
    expect(profile.avatarBytes, equals(base64Decode(_kValidPngBase64)));
    expect(profile.displayAcademicStage, '硕士研究生');
    expect(profile.displayPhone, '139****5678');
    expect(profile.enName, 'Si Li');
    expect(profile.major, '软件工程');
    expect(profile.enrollmentYm, '202409');
    expect(profile.campus, '校本部');
  });

  test('InfoUserProfile.avatarBytes returns null on malformed base64', () {
    const broken = InfoUserProfile(
      userId: '2024210002',
      avatarBase64: '!!!not-valid-base64!!!',
      academicStage: 'undergraduate',
      rawFields: <String, String>{},
    );
    expect(broken.avatarBytes, isNull);
    expect(broken.displayAcademicStage, '本科生');
  });

  testWidgets(
    'InfoWorkbenchPage renders real IC card avatar and enriched metadata',
    (tester) async {
      const profile = InfoUserProfile(
        userId: '2024210002',
        name: '李四',
        unitName: '软件学院',
        identityType: '硕士研究生',
        username: 'lisi24',
        email: 'lisi24@mails.tsinghua.edu.cn',
        avatarBase64: _kValidPngBase64,
        avatarContentType: 'image/png',
        academicStage: 'graduate',
        maskedPhone: '139****5678',
        rawFields: <String, String>{},
      );

      await tester.pumpWidget(
        _wrapTestApp(const InfoWorkbenchPage(), profile),
      );
      await tester.pumpAndSettle();

      expect(
        find.byKey(const Key('info_workbench_user_profile_header')),
        findsOneWidget,
      );
      expect(
        find.byKey(const Key('info_workbench_user_profile_avatar')),
        findsOneWidget,
      );
      expect(find.text('李四'), findsOneWidget);
      expect(find.text('硕士研究生'), findsOneWidget);
      expect(find.textContaining('软件学院'), findsOneWidget);
      expect(find.textContaining('lisi24@mails.tsinghua.edu.cn'), findsOneWidget);
      expect(find.textContaining('139****5678'), findsOneWidget);
    },
  );

  testWidgets(
    'InfoWorkbenchPage falls back to monogram when avatar base64 is invalid',
    (tester) async {
      const profile = InfoUserProfile(
        userId: '2024210003',
        name: '王五',
        unitName: '计算机系',
        username: 'wangwu24',
        avatarBase64: '%%%broken%%%',
        rawFields: <String, String>{},
      );

      await tester.pumpWidget(
        _wrapTestApp(const InfoWorkbenchPage(), profile),
      );
      await tester.pumpAndSettle();

      expect(
        find.byKey(const Key('info_workbench_user_profile_avatar')),
        findsNothing,
      );
      expect(find.text('王'), findsOneWidget);
      expect(find.textContaining('@wangwu24'), findsOneWidget);
    },
  );

  testWidgets(
    'UseregLoginPage prefills English username without auto-fetching captcha when autoFetchCaptcha is false',
    (tester) async {
      final runtime = _CountingUseregRuntime();
      await tester.pumpWidget(
        MaterialApp(
          theme: ThudoTheme.light(),
          home: FTheme(
            data: FTheme.neutral.light.desktop,
            platform: FPlatformVariant.macOS,
            child: FToaster(
              child: UseregLoginPage(
                runtime: Future<UseregRuntimeGateway>.value(runtime),
                initialUsername: 'lisi24',
                autoFetchCaptcha: false,
                onSessionChanged: () {},
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('lisi24'), findsOneWidget);
      expect(runtime.startCalls, 0);
    },
  );

  testWidgets(
    'InfoDepartmentPage hoists my department shortcut chip from InfoUserProfile',
    (tester) async {
      const profile = InfoUserProfile(
        userId: '2024210002',
        name: '李四',
        unitCode: '400',
        unitName: '软件学院',
        academicStage: 'graduate',
        rawFields: <String, String>{},
      );
      final gateway = _ProfileEnrichmentGateway(profile);
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            thuKitInfoPortalProvider.overrideWith((ref) async => gateway),
            infoUserProfileProvider.overrideWith((ref) async => profile),
            infoDepartmentGuideUnitsProvider.overrideWith(
              (ref) async => const <DepartmentGuideUnit>[
                DepartmentGuideUnit(code: 'jwc', name: '教务处'),
                DepartmentGuideUnit(code: '400', name: '软件学院'),
              ],
            ),
            infoDepartmentDirectoryProvider.overrideWith(
              (ref) async => const <DepartmentDirectoryEntry>[],
            ),
          ],
          child: MaterialApp(
            theme: ThudoTheme.light(),
            home: FTheme(
              data: FTheme.neutral.light.desktop,
              platform: FPlatformVariant.macOS,
              child: const FToaster(child: InfoDepartmentPage()),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(
        find.byKey(const Key('info_department_my_unit_pill')),
        findsOneWidget,
      );
      expect(find.text('我的院系 · 软件学院'), findsOneWidget);
      expect(find.byKey(const Key('info_department_unit_400')), findsNothing);
      expect(find.byKey(const Key('info_department_unit_jwc')), findsOneWidget);
    },
  );

  testWidgets(
    'InfoServiceHallPage hoists my role and my department chips from InfoUserProfile',
    (tester) async {
      const profile = InfoUserProfile(
        userId: '2024210002',
        name: '李四',
        unitCode: '400',
        unitName: '软件学院',
        academicStage: 'graduate',
        rawFields: <String, String>{},
      );
      final gateway = _ProfileEnrichmentGateway(profile);
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            thuKitInfoPortalProvider.overrideWith((ref) async => gateway),
            infoUserProfileProvider.overrideWith((ref) async => profile),
            infoServiceHallCountProvider.overrideWith(
              (ref) async => const InfoServiceHallCount(
                onlineCount: 10,
                totalItems: 20,
                totalViews: 100,
              ),
            ),
            infoServiceHallInitCodesProvider.overrideWith(
              (ref) async => const InfoServiceHallInitCodes(
                roles: <InfoServiceHallCodeOption>[
                  InfoServiceHallCodeOption(code: 'r1', name: '本科生'),
                  InfoServiceHallCodeOption(code: 'r2', name: '研究生'),
                ],
                businessTypes: <InfoServiceHallCodeOption>[],
                handlingModes: <InfoServiceHallCodeOption>[],
                departments: <InfoServiceHallCodeOption>[],
              ),
            ),
            infoServiceDepartmentsProvider.overrideWith(
              (ref) async => const <Map<String, dynamic>>[
                <String, dynamic>{'code': 'jwc', 'name': '教务处'},
                <String, dynamic>{'code': '400', 'name': '软件学院'},
              ],
            ),
            infoServiceHallNoticesProvider.overrideWith(
              (ref) async => const <Map<String, dynamic>>[],
            ),
          ],
          child: MaterialApp(
            theme: ThudoTheme.light(),
            home: FTheme(
              data: FTheme.neutral.light.desktop,
              platform: FPlatformVariant.macOS,
              child: const FToaster(child: InfoServiceHallPage()),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(
        find.byKey(const Key('info_service_hall_my_role_pill')),
        findsOneWidget,
      );
      expect(find.text('与我相关 · 研究生'), findsOneWidget);
      expect(
        find.byKey(const Key('info_service_hall_my_dept_chip')),
        findsOneWidget,
      );
      expect(find.text('我的院系 · 软件学院'), findsOneWidget);
    },
  );

  testWidgets(
    'AccountManagementPanel infers graduate stage from InfoUserProfile when logged in with English username',
    (tester) async {
      const profile = InfoUserProfile(
        userId: '2024210002',
        name: '李四',
        username: 'lisi24',
        academicStage: 'graduate',
        rawFields: <String, String>{},
      );
      final runtime = _EnglishUsernameStageRuntime();
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            campusRuntimeProvider.overrideWith((ref) async => runtime),
            appSettingsStoreProvider.overrideWithValue(_InMemorySettingsStore()),
            campusAccountSessionsProvider.overrideWith(
              (ref) async => runtime.accountSessions(),
            ),
            infoUserProfileProvider.overrideWith((ref) async => profile),
          ],
          child: MaterialApp(
            theme: ThudoTheme.light(),
            home: FTheme(
              data: FTheme.neutral.light.desktop,
              platform: FPlatformVariant.macOS,
              child: FToaster(
                child: Scaffold(
                  body: SingleChildScrollView(
                    child: AccountManagementPanel(
                      onIdentityLogin: () {},
                      onSelfServiceLogin: () async {},
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(runtime.lastInferredUsername, '2024210002');
      expect(find.text('研究生 · 自动推断'), findsOneWidget);
    },
  );
}

class _CountingUseregRuntime implements UseregRuntimeGateway {
  int startCalls = 0;

  @override
  Future<UseregCaptcha> startUseregLogin({
    required String username,
    required String password,
  }) async {
    startCalls++;
    throw UnimplementedError();
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => throw UnimplementedError();
}

class _InMemorySettingsStore implements AppSettingsStore {
  AppSettingsState saved = const AppSettingsState();

  @override
  Future<AppSettingsState> load() async => saved;

  @override
  Future<void> save(AppSettingsState settings) async {
    saved = settings;
  }
}

class _EnglishUsernameStageRuntime
    implements
        CampusRuntimeGateway,
        CampusAccountManagementRuntimeGateway,
        AcademicStageInferenceRuntimeGateway {
  String? lastInferredUsername;

  static const _identity = CampusRuntimeStatus(
    state: 'authenticated',
    username: 'lisi24',
    secondFactorMethods: <String>[],
    maskedPhone: null,
    overviewAvailable: false,
    automaticRecoveryEnabled: false,
    error: null,
  );

  static const _selfService = CampusAccountSession(
    state: 'signed_out',
    username: null,
    requiresIdentity: false,
  );

  @override
  Future<CampusRuntimeStatus> status() async => _identity;

  @override
  Future<CampusAccountSessions> accountSessions() async =>
      const CampusAccountSessions(
        identity: _identity,
        selfService: _selfService,
      );

  @override
  Future<bool?> inferAcademicStage({required String username}) async {
    lastInferredUsername = username;
    return RegExp(r'^\d{10}$').hasMatch(username) ? true : null;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => throw UnimplementedError();
}
