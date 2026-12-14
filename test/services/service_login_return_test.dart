import 'package:forui/forui.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:thudo/app.dart';
import 'package:thudo/data/campus_runtime.dart';
import 'package:thudo/data/residence_preferences.dart';
import 'package:thudo/features/auth/login_page.dart';
import 'package:thudo/features/services/widgets/service_card.dart';
import 'package:thudo/state/campus_auth_controller.dart';
import 'package:thudo/state/residence_preferences_controller.dart';
import 'package:thudo/state/thos_controller.dart';

import '../functional_pages/functional_pages_test.dart' show FixtureGateway;

class _FixtureResidenceStore implements ResidencePreferencesStore {
  @override
  Future<ResidencePreferences> load(String? account) async =>
      const ResidencePreferences(dormitoryPromptSkipped: true);

  @override
  Future<ResidencePreferences> save(
    String? account,
    ResidencePreferences value,
  ) async => value;
}

class _ExpiringCard extends FixtureGateway {
  _ExpiringCard({this.expireDuringRead = true}) : super('campus_card');
  bool expired = false;
  bool expireDuringRead;
  String account = 'fixture-user';

  @override
  Future<CampusRuntimeStatus> status() async => CampusRuntimeStatus(
    state: expired ? 'expired' : 'authenticated',
    username: account,
    secondFactorMethods: const [],
    overviewAvailable: !expired,
    automaticRecoveryEnabled: false,
  );

  @override
  Future<CampusCardAccount> loadCampusCardAccount() async {
    if (expireDuringRead) {
      hit('expired-read');
      expired = true;
      // Deliberately not localized auth wording: routing uses Runtime status.
      throw StateError('fixture remote read failed');
    }
    return super.loadCampusCardAccount();
  }

  @override
  Future<CampusRuntimeStatus> login({
    required String username,
    required String password,
    bool? graduate,
    bool stageSelectionExplicit = false,
    bool trustDevice = false,
    bool rememberCredentials = true,
  }) async {
    hit('login');
    expect(password, 'fixture-password');
    account = username;
    expired = false;
    expireDuringRead = false;
    availability = 'available';
    return status();
  }
}

class _ServiceExpiredCard extends _ExpiringCard {
  _ServiceExpiredCard() : super(expireDuringRead: false);
  bool firstRead = true;
  @override
  Future<CampusCardAccount> loadCampusCardAccount() async {
    if (firstRead) {
      firstRead = false;
      hit('expired-service-read');
      throw StateError('校园卡服务会话未建立，请先完成校园卡认证');
    }
    return super.loadCampusCardAccount();
  }
}

class _ExpiredTodos extends ThosPendingController {
  @override
  Future<ThosPending> build() async =>
      throw StateError('网上服务大厅会话已失效，请重新建立登录会话');
}

Future<void> _openCard(WidgetTester tester, _ExpiringCard gateway) async {
  await tester.binding.setSurfaceSize(const Size(1100, 850));
  addTearDown(() => tester.binding.setSurfaceSize(null));
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        campusRuntimeProvider.overrideWith((ref) async => gateway),
        residencePreferencesStoreProvider.overrideWithValue(
          _FixtureResidenceStore(),
        ),
      ],
      child: const ThudoApp(),
    ),
  );
  await tester.pumpAndSettle();
  final card = find.byWidgetPredicate(
    (widget) => widget is ServiceCard && widget.service.id == 'campus_card',
  );
  if (card.evaluate().isEmpty) {
    await tester.tap(find.text('全部服务'));
    await tester.pumpAndSettle();
  }
  await tester.ensureVisible(card);
  await tester.tap(card);
  await tester.pumpAndSettle();
}

Future<void> _login(
  WidgetTester tester, {
  String account = 'fixture-user',
}) async {
  final login = tester.widget<LoginPage>(find.byType(LoginPage));
  await login.onSubmit(account, 'fixture-password', true, true, false, false);
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('expired homepage todos open the login form on a narrow screen', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(390, 900));
    tester.platformDispatcher.textScaleFactorTestValue = 1.4;
    addTearDown(() => tester.binding.setSurfaceSize(null));
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    final gateway = _ExpiringCard(expireDuringRead: false);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          campusRuntimeProvider.overrideWith((ref) async => gateway),
          residencePreferencesStoreProvider.overrideWithValue(
            _FixtureResidenceStore(),
          ),
          thosPendingProvider.overrideWith(_ExpiredTodos.new),
        ],
        child: const ThudoApp(),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('登录后查看待办'), findsOneWidget);
    expect(find.textContaining('重新建立登录会话'), findsNothing);
    expect(find.text('重试'), findsNothing);
    expect(tester.takeException(), isNull);
    final login = find.widgetWithText(FButton, '登录');
    await tester.ensureVisible(login);
    await tester.tap(login);
    await tester.pumpAndSettle();
    expect(find.byType(LoginPage), findsOneWidget);
    expect(gateway.calls['login'], isNull);
    expect(tester.takeException(), isNull);
  });

  testWidgets('service-only expiry offers login in place and reconnects once', (
    tester,
  ) async {
    final gateway = _ServiceExpiredCard();
    await _openCard(tester, gateway);
    expect(find.byType(LoginPage), findsNothing);
    expect(find.widgetWithText(FButton, '登录'), findsOneWidget);
    expect(gateway.calls['connect'], isNull);
    expect(gateway.calls['card'], isNull);
    await tester.tap(find.widgetWithText(FButton, '登录'));
    await tester.pumpAndSettle();
    expect(gateway.calls['connect'], 1);
    expect(gateway.calls['card'], 1);
    expect(gateway.calls['login'], isNull);
    expect(find.text('账户余额'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
  testWidgets(
    'expired card read opens login and returns after one explicit login',
    (tester) async {
      final gateway = _ExpiringCard();
      await _openCard(tester, gateway);
      expect(find.byType(LoginPage), findsOneWidget);
      expect(gateway.calls['expired-read'], 1);
      expect(gateway.calls['login'], isNull);
      expect(gateway.calls['connect'], isNull);
      await _login(tester);
      expect(find.byType(LoginPage), findsNothing);
      expect(
        find.byKey(const ValueKey('workspace-campus_card')),
        findsOneWidget,
      );
      expect(find.text('账户余额'), findsOneWidget);
      expect(gateway.calls['login'], 1);
      expect(gateway.calls['card'], 1);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'login restores the unified campus card workspace without replaying auth',
    (tester) async {
      final gateway = _ExpiringCard(expireDuringRead: false)
        ..availability = 'requires_service_session';
      await _openCard(tester, gateway);
      expect(
        find.byKey(const ValueKey('workspace-tab-read_card_transactions')),
        findsNothing,
      );
      gateway.expired = true;
      await tester.tap(find.byKey(const ValueKey('workspace-connect')));
      await tester.pumpAndSettle();
      expect(find.byType(LoginPage), findsOneWidget);
      expect(gateway.calls['connect'], isNull);
      await _login(tester);
      expect(gateway.calls['login'], 1);
      expect(gateway.calls['card'], 1);
      expect(gateway.calls['transactions'], 1);
      expect(find.text('账户余额'), findsOneWidget);
      expect(find.byKey(const ValueKey('card-date-range')), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('changing account clears the previous service continuation', (
    tester,
  ) async {
    final gateway = _ExpiringCard();
    await _openCard(tester, gateway);
    await _login(tester, account: 'another-fixture-user');
    expect(find.byKey(const ValueKey('workspace-campus_card')), findsNothing);
    expect(gateway.calls['card'], isNull);
    expect(tester.takeException(), isNull);
  });
}
