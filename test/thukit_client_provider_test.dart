import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:thudo/data/stable_device_identity.dart';
import 'package:thudo/data/thukit_failure.dart';
import 'package:thudo/data/thukit_registrar_read.dart';
import 'package:thudo/state/campus_auth_controller.dart';
import 'package:thudo/state/thukit_client_provider.dart';
import 'package:thudo/state/thukit_registrar_controller.dart';
import 'package:thukit/auth.dart'
    show
        AccountState,
        AccountStatus,
        AuthClient,
        AuthStatus,
        SelfServiceLoginResult,
        IdentityAuthClient,
        SelfServiceAuthClient,
        IdentitySessionPersistence,
        SharedDirectoryIdentitySessionPersistence;
import 'package:thukit/core.dart'
    show ClientCachePersistence, DirectoryClientCachePersistence, ThuKitClient;
import 'package:thukit/read.dart' as provenance;
import 'package:thukit/registrar_calendar.dart' as registrar_sdk;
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

class _FakeSelfServiceAuthClient implements SelfServiceAuthClient {
  _FakeSelfServiceAuthClient(this._owner);

  final _FakeThuKitClient _owner;
  int submitCaptchaCalls = 0;

  @override
  Future<SelfServiceLoginResult> submitCaptcha({
    required String answer,
    String? smsCode,
  }) async {
    submitCaptchaCalls++;
    return SelfServiceLoginResult(
      status: _owner.buildStatus(),
      requiresInteraction: false,
      credentialsSaved: false,
    );
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _FakeAuthClient implements AuthClient {
  _FakeAuthClient(this._owner)
      : identity = _FakeIdentityAuthClient(_owner),
        selfService = _FakeSelfServiceAuthClient(_owner);

  final _FakeThuKitClient _owner;

  @override
  final _FakeIdentityAuthClient identity;

  @override
  final _FakeSelfServiceAuthClient selfService;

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
  Object? revalidateError;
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



class _FailingExamsRegistrarRead implements ThuKitRegistrarRead {
  int examCalls = 0;

  @override
  Future<provenance.ReadResult<registrar_sdk.ExamReport>> exams({
    provenance.ReadPolicy policy = provenance.ReadPolicy.preferFreshCache,
  }) async {
    examCalls++;
    throw const ThuKitFailure(
      service: 'registrar',
      code: 'session_required',
    );
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  group('thuKitClientProvider shared Identity session', () {
    test(
      'shares ThuKit Rust session directory and auto-revalidates restoredUnverified into authenticated',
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
        ClientCachePersistence? capturedCachePolicy;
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
              deviceIdentitySeed,
            }) async {
              capturedIdentityPolicy = identitySession;
              capturedCachePolicy = cache;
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
        expect(
          capturedCachePolicy,
          isA<DirectoryClientCachePersistence>().having(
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
            deviceIdentitySeed,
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
              deviceIdentitySeed,
            }) async => fake),
          ],
        );
        addTearDown(container.dispose);

        final client = await container.read(thuKitClientProvider.future);
        expect(identical(client, fake), isTrue);
        expect(fake.revalidateCalls, 1);
      },
    );

    test(
      'revalidates restoredUnverified client automatically when network returns and reconcileSession / resumeSessionRecovery succeeds',
      () async {
        final tempSupport = await Directory.systemTemp.createTemp(
          'thudo_support_reconnect_',
        );
        final tempRustSession = await Directory.systemTemp.createTemp(
          'thudo_rust_reconnect_',
        );
        addTearDown(() async {
          await tempSupport.delete(recursive: true);
          await tempRustSession.delete(recursive: true);
        });

        final fakeClient = _FakeThuKitClient(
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
              deviceIdentitySeed,
            }) async => fakeClient),
          ],
        );
        addTearDown(container.dispose);

        // 1. Offline launch: client init fails revalidation transiently and
        //    remains restoredUnverified, so auth builds as expired until
        //    network returns and session recovery succeeds.
        final authState = await container.read(campusAuthProvider.future);
        expect(authState.phase, CampusAuthPhase.expired);

        final client = await container.read(thuKitClientProvider.future);
        expect(identical(client, fakeClient), isTrue);
        expect(fakeClient.revalidateCalls, 1);
        expect(fakeClient.identityState, AccountState.restoredUnverified);
        await expectLater(
          client.sports.readVenueUserCredit(),
          throwsA(isA<StateError>()),
        );

        // 2. Network returns -> foreground resume / reconcileSession promotes
        //    the stuck restoredUnverified client to authenticated.
        fakeClient.revalidateError = null;
        await container.read(campusAuthProvider.notifier).resumeSessionRecovery();

        expect(fakeClient.revalidateCalls, greaterThanOrEqualTo(2));
        expect(fakeClient.identityState, AccountState.authenticated);
        expect(
          container.read(campusAuthProvider).requireValue.isAuthenticated,
          isTrue,
        );
        final credit = await client.sports.readVenueUserCredit();
        expect(credit, hasLength(1));
      },
    );

    test(
      'completeUseregLogin and finishNetworkLoginFlow reuse unified thuKitClientProvider',
      () async {
        final tempSupport = await Directory.systemTemp.createTemp(
          'thudo_support_usereg_',
        );
        final tempRustSession = await Directory.systemTemp.createTemp(
          'thudo_rust_usereg_',
        );
        addTearDown(() async {
          await tempSupport.delete(recursive: true);
          await tempRustSession.delete(recursive: true);
        });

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
              deviceIdentitySeed,
            }) async {
              final client = _FakeThuKitClient(
                identityState: AccountState.restoredUnverified,
              );
              createdClients.add(client);
              return client;
            }),
          ],
        );
        addTearDown(container.dispose);

        await container.read(campusAuthProvider.future);
        await container.read(thuKitClientProvider.future);
        expect(createdClients, hasLength(1));

        await container
            .read(campusAuthProvider.notifier)
            .completeUseregLogin(verifyCode: '1234');
        expect(createdClients.first.auth.selfService.submitCaptchaCalls, 1);

        container
            .read(campusAuthProvider.notifier)
            .finishNetworkLoginFlow(createdClients.first.buildStatus());
        final activeClient = await container.read(thuKitClientProvider.future);
        expect(identical(activeClient, createdClients.first), isTrue);
        expect(createdClients, hasLength(1));
        expect(createdClients.first.disposed, isFalse);
        expect(
          container.read(campusAuthProvider).requireValue.isAuthenticated,
          isTrue,
        );
      },
    );

    test(
      'startup revalidation runs once and campusAuthProvider.reconcileSession never invalidates client or spins when offline or expired',
      () async {
        final tempSupport = await Directory.systemTemp.createTemp(
          'thudo_support_no_spin_',
        );
        final tempRustSession = await Directory.systemTemp.createTemp(
          'thudo_rust_no_spin_',
        );
        addTearDown(() async {
          await tempSupport.delete(recursive: true);
          await tempRustSession.delete(recursive: true);
        });

        final createdClients = <_FakeThuKitClient>[];
        final fakeRegistrar = _FailingExamsRegistrarRead();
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
              deviceIdentitySeed,
            }) async {
              final client = _FakeThuKitClient(
                identityState: AccountState.restoredUnverified,
                revalidateError: StateError('offline'),
              );
              createdClients.add(client);
              return client;
            }),
            thuKitRegistrarReadProvider.overrideWith((ref) async {
              await ref.watch(thuKitClientProvider.future);
              return fakeRegistrar;
            }),
          ],
        );
        addTearDown(container.dispose);

        final clientSub = container.listen(thuKitClientProvider, (_, _) {});
        addTearDown(clientSub.close);
        final authSub = container.listen(campusAuthProvider, (_, _) {});
        addTearDown(authSub.close);
        await container.read(campusAuthProvider.future);

        final examsSub = container.listen(thuKitExamsProvider, (_, _) {});
        addTearDown(examsSub.close);

        await expectLater(
          container.read(thuKitExamsProvider.future),
          throwsA(isA<ThuKitFailure>()),
        );
        // Pump several event loop turns to verify no teardown/rebuild spin loop occurs.
        for (var i = 0; i < 5; i++) {
          await Future<void>.delayed(const Duration(milliseconds: 10));
        }

        expect(createdClients, hasLength(1));
        expect(createdClients.single.disposed, isFalse);
        // Startup failed once -> CampusAuthController cooldown suppresses redundant immediate revalidation.
        expect(createdClients.single.revalidateCalls, 1);
        expect(fakeRegistrar.examCalls, 1);

        // Cooldown-respecting reconcileSession in expired state does not recreate client or spin.
        createdClients.single.identityState = AccountState.expired;
        await container
            .read(campusAuthProvider.notifier)
            .reconcileSession(respectCooldown: true);
        expect(
          container.read(campusAuthProvider).value?.isAuthenticated,
          isFalse,
        );
        expect(createdClients, hasLength(1));
        expect(createdClients.single.disposed, isFalse);
        expect(createdClients.single.revalidateCalls, 1);
      },
    );

    test(
      'forwards resolved deviceIdentitySeed into ThuKitClientCreator',
      () async {
        final tempSupport = await Directory.systemTemp.createTemp(
          'thudo_support_device_seed_',
        );
        final tempRustSession = await Directory.systemTemp.createTemp(
          'thudo_rust_device_seed_',
        );
        addTearDown(() async {
          await tempSupport.delete(recursive: true);
          await tempRustSession.delete(recursive: true);
        });

        String? capturedSeed;
        final fake = _FakeThuKitClient(identityState: AccountState.signedOut);
        final container = ProviderContainer(
          overrides: [
            thuKitSupportDirectoryProvider.overrideWithValue(
              () async => tempSupport,
            ),
            thuKitRustSessionDirectoryProvider.overrideWithValue(
              () => tempRustSession,
            ),
            deviceIdentitySeedResolverProvider.overrideWithValue(
              () async => 'stable-platform-udid-42',
            ),
            thuKitClientCreatorProvider.overrideWithValue(({
              required cache,
              required authCredentials,
              required identitySession,
              required networkProfiles,
              deviceIdentitySeed,
            }) async {
              capturedSeed = deviceIdentitySeed;
              return fake;
            }),
          ],
        );
        addTearDown(container.dispose);

        await container.read(thuKitClientProvider.future);
        expect(capturedSeed, 'stable-platform-udid-42');
      },
    );
  });
}
