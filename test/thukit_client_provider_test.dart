import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:thudo/state/thukit_client_provider.dart';
import 'package:thukit/auth.dart'
    show
        AccountState,
        AccountStatus,
        AuthClient,
        AuthStatus,
        IdentityAuthClient,
        IdentitySessionPersistence,
        SharedDirectoryIdentitySessionPersistence;
import 'package:thukit/core.dart' show ThuKitClient;
import 'package:thukit/sports.dart' as sdk;

class _FakeIdentityAuthClient implements IdentityAuthClient {
  _FakeIdentityAuthClient(this._owner);

  final _FakeThuKitClient _owner;

  @override
  Future<AuthStatus> revalidateRestoredSession() async {
    _owner.revalidateCalls++;
    if (_owner.revalidateError != null) {
      throw _owner.revalidateError!;
    }
    if (_owner.identityState == AccountState.restoredUnverified) {
      _owner.identityState = AccountState.authenticated;
    }
    return _owner.buildStatus();
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _FakeAuthClient implements AuthClient {
  _FakeAuthClient(this._owner) : identity = _FakeIdentityAuthClient(_owner);

  final _FakeThuKitClient _owner;

  @override
  final _FakeIdentityAuthClient identity;

  @override
  Future<AuthStatus> status() async => _owner.buildStatus();

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _FakeSportsClient implements sdk.SportsClient {
  _FakeSportsClient(this._owner);

  final _FakeThuKitClient _owner;

  @override
  Future<List<sdk.VenueCreditRecord>> readVenueUserCredit({
    int pageNum = 1,
    int pageSize = 20,
  }) async {
    if (_owner.identityState != AccountState.authenticated) {
      throw StateError('请先完成统一认证');
    }
    return const [
      sdk.VenueCreditRecord(
        sceneName: '气膜馆',
        occurDate: '2026-12-15',
        score: 100,
        kindType: '正常',
        active: true,
        memo: '',
      ),
    ];
  }

  @override
  Future<List<sdk.VenueHistoryRecord>> readVenueHistoryRecords({
    required String year,
    required String startDate,
    required String endDate,
    int pageNum = 1,
    int pageSize = 20,
  }) async {
    if (_owner.identityState != AccountState.authenticated) {
      throw StateError('请先完成统一认证');
    }
    return const [
      sdk.VenueHistoryRecord(
        resvUuid: 'r-1',
        sceneName: '气膜馆',
        siteNames: ['1号羽毛球场'],
        title: '羽毛球',
        resvTime: '2026-12-15 18:00-19:00',
        status: '已完成',
      ),
    ];
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _FakeThuKitClient implements ThuKitClient {
  _FakeThuKitClient({
    required this.identityState,
    this.revalidateError,
  }) {
    auth = _FakeAuthClient(this);
    sports = _FakeSportsClient(this);
  }

  AccountState identityState;
  final Object? revalidateError;
  int revalidateCalls = 0;
  bool disposed = false;

  @override
  late final _FakeAuthClient auth;

  @override
  late final _FakeSportsClient sports;

  AuthStatus buildStatus() => AuthStatus(
    identity: AccountStatus(identityState, username: '2026000001'),
    selfService: const AccountStatus(AccountState.signedOut),
  );

  @override
  void dispose() {
    disposed = true;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  group('thuKitClientProvider shared Identity session', () {
    test(
      'shares CampusRuntime Rust session directory and auto-revalidates restoredUnverified into authenticated',
      () async {
        final tempSupport = await Directory.systemTemp.createTemp(
          'thudo_support_',
        );
        final tempRustSession = await Directory.systemTemp.createTemp(
          'thudo_rust_session_',
        );
        addTearDown(() async {
          await tempSupport.delete(recursive: true);
          await tempRustSession.delete(recursive: true);
        });

        IdentitySessionPersistence? capturedIdentityPolicy;
        final createdClients = <_FakeThuKitClient>[];

        final container = ProviderContainer(
          overrides: [
            thuKitSupportDirectoryProvider.overrideWithValue(
              () async => tempSupport,
            ),
            thuKitRustSessionDirectoryProvider.overrideWithValue(
              () => tempRustSession,
            ),
            thuKitClientCreatorProvider.overrideWithValue(({
              required cache,
              required authCredentials,
              required identitySession,
              required networkProfiles,
            }) async {
              capturedIdentityPolicy = identitySession;
              final client = _FakeThuKitClient(
                identityState: AccountState.restoredUnverified,
              );
              createdClients.add(client);
              return client;
            }),
          ],
        );
        addTearDown(container.dispose);

        final client = await container.read(thuKitClientProvider.future);
        expect(
          capturedIdentityPolicy,
          isA<SharedDirectoryIdentitySessionPersistence>().having(
            (p) => p.root,
            'root',
            tempRustSession.path,
          ),
        );
        expect(createdClients.single.revalidateCalls, 1);
        expect(createdClients.single.identityState, AccountState.authenticated);

        // Downstream authenticated SDK reads succeed without session_required.
        final credits = await client.sports.readVenueUserCredit();
        expect(credits, hasLength(1));
        expect(credits.first.score, 100);

        final history = await client.sports.readVenueHistoryRecords(
          year: '2026',
          startDate: '2026-01-01',
          endDate: '2026-12-31',
        );
        expect(history, hasLength(1));

        // After auth transition invalidates thuKitClientProvider, the rebuilt
        // client disposes the old handle and revalidates again cleanly.
        container.invalidate(thuKitClientProvider);
        final rebuilt = await container.read(thuKitClientProvider.future);
        expect(createdClients.first.disposed, isTrue);
        expect(createdClients, hasLength(2));
        expect(createdClients.last.revalidateCalls, 1);
        expect(
          (await rebuilt.auth.status()).identity.state,
          AccountState.authenticated,
        );
      },
    );

    test('skips revalidation when Identity is signedOut', () async {
      final tempSupport = await Directory.systemTemp.createTemp(
        'thudo_support_signed_out_',
      );
      final tempRustSession = await Directory.systemTemp.createTemp(
        'thudo_rust_signed_out_',
      );
      addTearDown(() async {
        await tempSupport.delete(recursive: true);
        await tempRustSession.delete(recursive: true);
      });

      final fake = _FakeThuKitClient(identityState: AccountState.signedOut);
      final container = ProviderContainer(
        overrides: [
          thuKitSupportDirectoryProvider.overrideWithValue(
            () async => tempSupport,
          ),
          thuKitRustSessionDirectoryProvider.overrideWithValue(
            () => tempRustSession,
          ),
          thuKitClientCreatorProvider.overrideWithValue(({
            required cache,
            required authCredentials,
            required identitySession,
            required networkProfiles,
          }) async => fake),
        ],
      );
      addTearDown(container.dispose);

      await container.read(thuKitClientProvider.future);
      expect(fake.revalidateCalls, 0);
    });

    test(
      'returns client cleanly when revalidation fails transiently (e.g. offline)',
      () async {
        final tempSupport = await Directory.systemTemp.createTemp(
          'thudo_support_offline_',
        );
        final tempRustSession = await Directory.systemTemp.createTemp(
          'thudo_rust_offline_',
        );
        addTearDown(() async {
          await tempSupport.delete(recursive: true);
          await tempRustSession.delete(recursive: true);
        });

        final fake = _FakeThuKitClient(
          identityState: AccountState.restoredUnverified,
          revalidateError: StateError('offline'),
        );
        final container = ProviderContainer(
          overrides: [
            thuKitSupportDirectoryProvider.overrideWithValue(
              () async => tempSupport,
            ),
            thuKitRustSessionDirectoryProvider.overrideWithValue(
              () => tempRustSession,
            ),
            thuKitClientCreatorProvider.overrideWithValue(({
              required cache,
              required authCredentials,
              required identitySession,
              required networkProfiles,
            }) async => fake),
          ],
        );
        addTearDown(container.dispose);

        final client = await container.read(thuKitClientProvider.future);
        expect(identical(client, fake), isTrue);
        expect(fake.revalidateCalls, 1);
      },
    );
  });
}
