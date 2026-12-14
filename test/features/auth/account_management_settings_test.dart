import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:thudo/core/core.dart';
import 'package:thudo/data/app_data_reset.dart';
import 'package:thudo/data/campus_runtime.dart';
import 'package:thudo/features/auth/account_management_panel.dart';
import 'package:thudo/state/app_settings_controller.dart';
import 'package:thudo/state/campus_auth_controller.dart';

class _MemoryAppSettingsStore implements AppSettingsStore {
  AppSettingsState saved = const AppSettingsState();

  @override
  Future<AppSettingsState> load() async => saved;

  @override
  Future<void> save(AppSettingsState settings) async {
    saved = settings;
  }
}

class _SettingsRuntimeFixture
    implements
        CampusRuntimeGateway,
        CampusAccountManagementRuntimeGateway,
        AcademicStageInferenceRuntimeGateway {
  _SettingsRuntimeFixture({this.inferredGraduate = false});

  final bool? inferredGraduate;
  int inferCalls = 0;

  CampusRuntimeStatus campus = const CampusRuntimeStatus(
    state: 'authenticated',
    username: '2024010001',
    secondFactorMethods: [],
    maskedPhone: null,
    overviewAvailable: false,
    automaticRecoveryEnabled: false,
    error: null,
  );

  CampusAccountSession network = const CampusAccountSession(
    state: 'authenticated',
    username: '2024010001',
    requiresIdentity: false,
  );

  @override
  Future<CampusRuntimeStatus> status() async => campus;

  @override
  Future<CampusAccountSessions> accountSessions() async =>
      CampusAccountSessions(identity: campus, selfService: network);

  @override
  Future<bool?> inferAcademicStage({required String username}) async {
    inferCalls++;
    return inferredGraduate;
  }

  @override
  Future<CampusRuntimeStatus> logoutIdentity() async {
    campus = const CampusRuntimeStatus(
      state: 'signed_out',
      username: null,
      secondFactorMethods: [],
      maskedPhone: null,
      overviewAvailable: false,
      automaticRecoveryEnabled: false,
      error: null,
    );
    return campus;
  }

  @override
  Future<CampusAccountSessions> logoutUsereg() async {
    network = const CampusAccountSession(
      state: 'signed_out',
      username: null,
      requiresIdentity: false,
    );
    return accountSessions();
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  group('AccountManagementPanel global settings', () {
    testWidgets(
      'switches theme mode, academic stage, clears cache, and preserves shortcuts',
      (tester) async {
        final runtime = _SettingsRuntimeFixture(inferredGraduate: false);
        final store = _MemoryAppSettingsStore();
        var extraCacheClears = 0;

        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              campusRuntimeProvider.overrideWith((ref) async => runtime),
              appSettingsStoreProvider.overrideWithValue(store),
              extraServiceCacheClearerProvider.overrideWithValue(() async {
                extraCacheClears++;
              }),
              appSupportDirectoryProvider.overrideWithValue(() async => null),
            ],
            child: Consumer(
              builder: (context, ref, _) {
                final themeMode = ref.watch(
                  appSettingsProvider.select((s) => s.themeMode),
                );
                return MaterialApp(
                  theme: ThudoTheme.light(),
                  darkTheme: ThudoTheme.dark(),
                  themeMode: themeMode,
                  home: Scaffold(
                    body: SingleChildScrollView(
                      child: AccountManagementPanel(
                        onIdentityLogin: () {},
                        onSelfServiceLogin: () async {},
                      ),
                    ),
                  ),
                );
              },
            ),
          ),
        );
        await tester.pumpAndSettle();

        // Preserves existing WebView shortcuts and account logout controls.
        expect(find.text('修改统一身份密码'), findsOneWidget);
        expect(find.text('个人信息维护'), findsOneWidget);
        expect(find.text('校园卡门禁授权'), findsOneWidget);
        expect(find.text('退出此账号'), findsNWidgets(2));
        expect(find.text('退出登录'), findsNothing);

        // Theme mode switching.
        expect(
          find.byKey(const ValueKey<String>('settings-theme-mode')),
          findsOneWidget,
        );
        await tester.tap(find.text('深色'));
        await tester.pumpAndSettle();
        final darkBrightness = Theme.of(
          tester.element(find.byType(AccountManagementPanel)),
        ).brightness;
        expect(darkBrightness, Brightness.dark);
        expect(store.saved.themeMode, ThemeMode.dark);

        await tester.tap(find.text('浅色'));
        await tester.pumpAndSettle();
        final lightBrightness = Theme.of(
          tester.element(find.byType(AccountManagementPanel)),
        ).brightness;
        expect(lightBrightness, Brightness.light);
        expect(store.saved.themeMode, ThemeMode.light);

        // Academic stage inferred first, then manually switched & persisted.
        expect(runtime.inferCalls, greaterThanOrEqualTo(1));
        await tester.ensureVisible(find.text('研究生'));
        await tester.tap(find.text('研究生'));
        await tester.pumpAndSettle();
        expect(store.saved.academicStage, AcademicStage.graduate);
        expect(find.text('已切换培养阶段为：研究生'), findsWidgets);

        // Clear local cache calls clearExtraServiceCache and shows feedback.
        await tester.ensureVisible(
          find.byKey(const ValueKey<String>('settings-clear-cache-button')),
        );
        await tester.tap(
          find.byKey(const ValueKey<String>('settings-clear-cache-button')),
        );
        await tester.pumpAndSettle();
        expect(extraCacheClears, 1);
        expect(store.saved.academicStage, AcademicStage.graduate);
        expect(find.text('已清除本地缓存'), findsWidgets);
        expect(tester.takeException(), isNull);
      },
    );

    testWidgets('renders cleanly at 360px mobile width without overflow', (
      tester,
    ) async {
      await tester.binding.setSurfaceSize(const Size(360, 800));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      final runtime = _SettingsRuntimeFixture();
      final store = _MemoryAppSettingsStore();

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            campusRuntimeProvider.overrideWith((ref) async => runtime),
            appSettingsStoreProvider.overrideWithValue(store),
          ],
          child: MaterialApp(
            theme: ThudoTheme.dark(),
            home: Scaffold(
              body: SingleChildScrollView(
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: AccountManagementPanel(
                    onIdentityLogin: () {},
                    onSelfServiceLogin: () async {},
                  ),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    });

    testWidgets(
      'reset all local data button prompts for confirmation before resetting',
      (tester) async {
        final runtime = _SettingsRuntimeFixture();
        final store = _MemoryAppSettingsStore();
        var resetCalls = 0;

        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              campusRuntimeProvider.overrideWith((ref) async => runtime),
              appSettingsStoreProvider.overrideWithValue(store),
            ],
            child: MaterialApp(
              theme: ThudoTheme.light(),
              home: Scaffold(
                body: SingleChildScrollView(
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: AccountManagementPanel(
                      onIdentityLogin: () {},
                      onSelfServiceLogin: () async {},
                      onResetLocalData: () async {
                        resetCalls++;
                        return const AppDataResetReport(
                          clearedDirectoriesCount: 2,
                          deletedEntriesCount: 6,
                          widgetStorageCleared: true,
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

        final resetButton = find.byKey(
          const ValueKey<String>('settings-reset-all-data-button'),
        );
        expect(resetButton, findsOneWidget);
        await tester.ensureVisible(resetButton);
        await tester.tap(resetButton);
        await tester.pumpAndSettle();

        await tester.tap(find.byKey(const ValueKey('cancel-reset-local-data')));
        await tester.pumpAndSettle();
        expect(resetCalls, 0);

        await tester.ensureVisible(resetButton);
        await tester.tap(resetButton);
        await tester.pumpAndSettle();
        await tester.tap(
          find.byKey(const ValueKey('confirm-reset-local-data')),
        );
        await tester.pumpAndSettle();
        expect(resetCalls, 1);
        expect(tester.takeException(), isNull);
      },
    );
  });
}
