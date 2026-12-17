import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:thudo/state/campus_account_sessions.dart';
import 'package:thudo/state/campus_auth_controller.dart';
import 'package:thudo/state/thukit_client_provider.dart';
import 'package:thukit/auth.dart'
    show AccountState, AccountStatus, AuthClient, AuthStatus;
import 'package:thukit/thukit.dart' as sdk;

class _FakeAuthClient implements AuthClient {
  _FakeAuthClient(this.statusHandler);

  Future<AuthStatus> Function() statusHandler;
  int statusCalls = 0;

  @override
  Future<AuthStatus> status() async {
    statusCalls++;
    return statusHandler();
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _FakeThuKitClient implements sdk.ThuKitClient {
  _FakeThuKitClient(this.auth);

  @override
  final _FakeAuthClient auth;

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _MutableAuthController extends CampusAuthController {
  _MutableAuthController(this._initial);

  final CampusAuthState _initial;

  @override
  Future<CampusAuthState> build() async => _initial;

  void setAuthState(CampusAuthState next) {
    state = AsyncData(next);
  }
}

void main() {
  group('CampusAccountSessionSnapshot.fromSdk', () {
    test('maps every AccountState variant accurately', () {
      final expected = <AccountState, String>{
        AccountState.signedOut: 'signed_out',
        AccountState.restoredUnverified: 'restored_unverified',
        AccountState.authenticating: 'authenticating',
        AccountState.needsInteraction: 'requires_second_factor',
        AccountState.authenticated: 'authenticated',
        AccountState.expired: 'expired',
        AccountState.unknown: 'unknown',
      };

      for (final entry in expected.entries) {
        final snapshot = CampusAccountSessionSnapshot.fromSdk(
          AccountStatus(entry.key, username: 'u-${entry.key.name}'),
          requiresIdentity: entry.key == AccountState.needsInteraction,
        );
        expect(snapshot.state, entry.value);
        expect(snapshot.username, 'u-${entry.key.name}');
        expect(
          snapshot.requiresIdentity,
          entry.key == AccountState.needsInteraction,
        );
      }
    });
  });

  group('CampusAccountSessionsSnapshot.fromAuthStatus', () {
    test('projects both identity and selfService independently', () {
      const authStatus = AuthStatus(
        identity: AccountStatus(
          AccountState.authenticated,
          username: '2024010001',
        ),
        selfService: AccountStatus(
          AccountState.expired,
          username: 'net-user',
        ),
      );

      final snapshot = CampusAccountSessionsSnapshot.fromAuthStatus(authStatus);

      expect(snapshot.identity.state, 'authenticated');
      expect(snapshot.identity.username, '2024010001');
      expect(snapshot.identity.requiresIdentity, isFalse);
      expect(snapshot.selfService.state, 'expired');
      expect(snapshot.selfService.username, 'net-user');
      expect(snapshot.selfService.requiresIdentity, isFalse);
    });
  });

  group('campusAccountSessionsProvider', () {
    test('reads AuthStatus from client and refreshes on phase/username changes without re-fetching on isBusy', () async {
      var currentStatus = const AuthStatus(
        identity: AccountStatus(AccountState.signedOut),
        selfService: AccountStatus(AccountState.signedOut),
      );
      final fakeAuth = _FakeAuthClient(() async => currentStatus);
      final authController = _MutableAuthController(
        const CampusAuthState.signedOut(),
      );
      final container = ProviderContainer(
        overrides: [
          campusAuthProvider.overrideWith(() => authController),
          thuKitClientProvider.overrideWith(
            (ref) async => _FakeThuKitClient(fakeAuth),
          ),
        ],
      );
      addTearDown(container.dispose);

      await container.read(campusAuthProvider.future);
      // Keep autoDispose provider alive across auth transitions.
      final sub = container.listen(campusAccountSessionsProvider, (_, _) {});
      addTearDown(sub.close);

      final initial = await container.read(
        campusAccountSessionsProvider.future,
      );
      expect(fakeAuth.statusCalls, 1);
      expect(initial.identity.state, 'signed_out');
      expect(initial.selfService.state, 'signed_out');

      // Transition to authenticated with dual accounts.
      currentStatus = const AuthStatus(
        identity: AccountStatus(
          AccountState.authenticated,
          username: 'student1',
        ),
        selfService: AccountStatus(
          AccountState.restoredUnverified,
          username: 'student1-net',
        ),
      );
      authController.setAuthState(
        const CampusAuthState(
          phase: CampusAuthPhase.authenticated,
          username: 'student1',
        ),
      );

      final updated = await container.read(
        campusAccountSessionsProvider.future,
      );
      expect(fakeAuth.statusCalls, 2);
      expect(updated.identity.state, 'authenticated');
      expect(updated.identity.username, 'student1');
      expect(updated.selfService.state, 'restored_unverified');
      expect(updated.selfService.username, 'student1-net');

      // Toggling isBusy alone must not trigger a redundant status() call.
      authController.setAuthState(
        const CampusAuthState(
          phase: CampusAuthPhase.authenticated,
          username: 'student1',
          isBusy: true,
        ),
      );
      await container.read(campusAccountSessionsProvider.future);
      expect(fakeAuth.statusCalls, 2);
    });

    test('propagates error when client.auth.status() fails', () async {
      final fakeAuth = _FakeAuthClient(() async {
        throw StateError('auth store unavailable');
      });
      final container = ProviderContainer(
        overrides: [
          campusAuthProvider.overrideWith(
            () => _MutableAuthController(const CampusAuthState.signedOut()),
          ),
          thuKitClientProvider.overrideWith(
            (ref) async => _FakeThuKitClient(fakeAuth),
          ),
        ],
      );
      addTearDown(container.dispose);

      await container.read(campusAuthProvider.future);
      final sub = container.listen(campusAccountSessionsProvider, (_, _) {});
      addTearDown(sub.close);
      await expectLater(
        container.read(campusAccountSessionsProvider.future),
        throwsA(isA<StateError>()),
      );
    });
  });
}
