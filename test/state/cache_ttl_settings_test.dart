import 'dart:io';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:thukit/auth.dart';
import 'package:thukit/core.dart';

import 'package:thudo/data/app_storage_layout.dart';
import 'package:thudo/features/diagnostics/cache_ttl_settings_page.dart';
import 'package:thudo/state/cache_ttl_settings_provider.dart';
import 'package:thudo/state/thukit_client_provider.dart';

class _FakeAuthClient implements AuthClient {
  @override
  Future<AuthStatus> status() async => const AuthStatus(
    identity: AccountStatus(AccountState.signedOut),
    selfService: AccountStatus(AccountState.signedOut),
  );

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _FakeCacheTtlThuKitClient implements ThuKitClient {
  _FakeCacheTtlThuKitClient({this.setError});

  final Object? setError;
  final List<CacheTtlConfig> appliedConfigs = <CacheTtlConfig>[];
  CacheTtlConfig currentConfig = defaultCacheTtlConfig;
  bool disposed = false;

  @override
  late final AuthClient auth = _FakeAuthClient();

  @override
  Future<CacheTtlConfig> getCacheTtlConfig() async => currentConfig;

  @override
  Future<CacheTtlConfig> setCacheTtlConfig(CacheTtlConfig config) async {
    if (setError != null) {
      throw setError!;
    }
    final normalized = normalizeCacheTtlConfig(config);
    appliedConfigs.add(normalized);
    currentConfig = normalized;
    return normalized;
  }

  @override
  void dispose() {
    disposed = true;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  group('cacheTtlSettingsProvider', () {
    test(
      'loads defaults when no persisted file exists and applies to client',
      () async {
        final tempSupport = await Directory.systemTemp.createTemp(
          'thudo_cache_ttl_default_',
        );
        addTearDown(() async => tempSupport.delete(recursive: true));

        final fakeClient = _FakeCacheTtlThuKitClient();
        final container = ProviderContainer(
          overrides: [
            thuKitSupportDirectoryProvider.overrideWithValue(
              () async => tempSupport,
            ),
            thuKitClientProvider.overrideWith((ref) async => fakeClient),
          ],
        );
        addTearDown(container.dispose);

        final loaded = await container.read(cacheTtlSettingsProvider.future);
        expect(loaded, defaultCacheTtlConfig);
        expect(loaded.scheduleSecs, 7 * 24 * 3600);
        expect(loaded.gradesSecs, 3 * 24 * 3600);
        expect(loaded.examsSecs, 3 * 24 * 3600);
        expect(loaded.coursesSecs, 7 * 24 * 3600);
        expect(loaded.announcementsSecs, 2 * 3600);
        expect(loaded.liveBalanceSecs, 1 * 3600);
        expect(loaded.transactionsSecs, 2 * 3600);

        expect(fakeClient.appliedConfigs, <CacheTtlConfig>[
          defaultCacheTtlConfig,
        ]);
      },
    );

    test(
      'updateConfig persists JSON, applies live to ThuKitClient, and reloads across containers',
      () async {
        final tempSupport = await Directory.systemTemp.createTemp(
          'thudo_cache_ttl_persist_',
        );
        addTearDown(() async => tempSupport.delete(recursive: true));

        final fakeClient1 = _FakeCacheTtlThuKitClient();
        final container1 = ProviderContainer(
          overrides: [
            thuKitSupportDirectoryProvider.overrideWithValue(
              () async => tempSupport,
            ),
            thuKitClientProvider.overrideWith((ref) async => fakeClient1),
          ],
        );

        await container1.read(cacheTtlSettingsProvider.future);

        const custom = CacheTtlConfig(
          scheduleSecs: 14 * 24 * 3600,
          gradesSecs: 1 * 24 * 3600,
          examsSecs: 6 * 3600,
          coursesSecs: 30 * 24 * 3600,
          announcementsSecs: 30 * 60,
          liveBalanceSecs: 15 * 60,
          transactionsSecs: 6 * 3600,
        );
        final updated = await container1
            .read(cacheTtlSettingsProvider.notifier)
            .updateConfig(custom);

        expect(updated, custom);
        expect(container1.read(cacheTtlSettingsProvider).value, custom);
        expect(fakeClient1.appliedConfigs.last, custom);

        final persistedFile = cacheTtlConfigFileForLayout(
          AppStorageLayout(tempSupport),
        );
        expect(await persistedFile.exists(), isTrue);
        container1.dispose();

        // Reload in a brand-new container and verify persisted config is
        // loaded from disk and applied to the new client.
        final fakeClient2 = _FakeCacheTtlThuKitClient();
        final container2 = ProviderContainer(
          overrides: [
            thuKitSupportDirectoryProvider.overrideWithValue(
              () async => tempSupport,
            ),
            thuKitClientProvider.overrideWith((ref) async => fakeClient2),
          ],
        );
        addTearDown(container2.dispose);

        final reloaded = await container2.read(cacheTtlSettingsProvider.future);
        expect(reloaded, custom);
        expect(fakeClient2.appliedConfigs, <CacheTtlConfig>[custom]);
      },
    );

    test(
      'resetToDefaults restores defaults, persists to disk, and applies live',
      () async {
        final tempSupport = await Directory.systemTemp.createTemp(
          'thudo_cache_ttl_reset_',
        );
        addTearDown(() async => tempSupport.delete(recursive: true));

        final fakeClient = _FakeCacheTtlThuKitClient();
        final container = ProviderContainer(
          overrides: [
            thuKitSupportDirectoryProvider.overrideWithValue(
              () async => tempSupport,
            ),
            thuKitClientProvider.overrideWith((ref) async => fakeClient),
          ],
        );
        addTearDown(container.dispose);

        await container.read(cacheTtlSettingsProvider.future);

        final modified = defaultCacheTtlConfig.copyWith(
          scheduleSecs: 30 * 24 * 3600,
          liveBalanceSecs: 15 * 60,
        );
        await container
            .read(cacheTtlSettingsProvider.notifier)
            .updateConfig(modified);
        expect(fakeClient.currentConfig, modified);

        final reset = await container
            .read(cacheTtlSettingsProvider.notifier)
            .resetToDefaults();
        expect(reset, defaultCacheTtlConfig);
        expect(fakeClient.currentConfig, defaultCacheTtlConfig);

        final onDisk = await loadPersistedCacheTtlConfig(
          AppStorageLayout(tempSupport),
        );
        expect(onDisk, defaultCacheTtlConfig);
      },
    );

    test(
      'thuKitClientProvider applies persisted CacheTtlConfig right after createClient',
      () async {
        final tempSupport = await Directory.systemTemp.createTemp(
          'thudo_cache_ttl_startup_',
        );
        final tempRustSession = await Directory.systemTemp.createTemp(
          'thudo_cache_ttl_rust_',
        );
        addTearDown(() async {
          await tempSupport.delete(recursive: true);
          await tempRustSession.delete(recursive: true);
        });

        final saved = defaultCacheTtlConfig.copyWith(
          scheduleSecs: 14 * 24 * 3600,
          announcementsSecs: 6 * 3600,
        );
        await savePersistedCacheTtlConfig(AppStorageLayout(tempSupport), saved);

        final fakeClient = _FakeCacheTtlThuKitClient();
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

        final client = await container.read(thuKitClientProvider.future);
        expect(identical(client, fakeClient), isTrue);
        expect(fakeClient.appliedConfigs, <CacheTtlConfig>[saved]);
      },
    );

    test(
      'thuKitClientProvider remains non-blocking when setCacheTtlConfig throws',
      () async {
        final tempSupport = await Directory.systemTemp.createTemp(
          'thudo_cache_ttl_error_',
        );
        final tempRustSession = await Directory.systemTemp.createTemp(
          'thudo_cache_ttl_error_rust_',
        );
        addTearDown(() async {
          await tempSupport.delete(recursive: true);
          await tempRustSession.delete(recursive: true);
        });

        await savePersistedCacheTtlConfig(
          AppStorageLayout(tempSupport),
          defaultCacheTtlConfig.copyWith(gradesSecs: 6 * 3600),
        );

        final fakeClient = _FakeCacheTtlThuKitClient(
          setError: StateError('bridge unavailable'),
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

        final client = await container.read(thuKitClientProvider.future);
        expect(identical(client, fakeClient), isTrue);
      },
    );

    test(
      'thuKitClientProvider pushes defaultCacheTtlConfig on startup even without persisted file',
      () async {
        final tempSupport = await Directory.systemTemp.createTemp(
          'thudo_cache_ttl_startup_default_',
        );
        final tempRustSession = await Directory.systemTemp.createTemp(
          'thudo_cache_ttl_startup_default_rust_',
        );
        addTearDown(() async {
          await tempSupport.delete(recursive: true);
          await tempRustSession.delete(recursive: true);
        });

        final fakeClient = _FakeCacheTtlThuKitClient();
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

        await container.read(thuKitClientProvider.future);
        expect(fakeClient.appliedConfigs, <CacheTtlConfig>[
          defaultCacheTtlConfig,
        ]);
      },
    );

    test('formatCacheTtlDuration formats minutes, hours, and days cleanly', () {
      expect(formatCacheTtlDuration(15 * 60), '15分钟');
      expect(formatCacheTtlDuration(30 * 60), '30分钟');
      expect(formatCacheTtlDuration(3600), '1小时');
      expect(formatCacheTtlDuration(6 * 3600), '6小时');
      expect(formatCacheTtlDuration(24 * 3600), '1天');
      expect(formatCacheTtlDuration(7 * 24 * 3600), '7天');
      expect(formatCacheTtlDuration(30 * 24 * 3600), '30天');
    });
  });

  group('CacheTtlSettingsPage', () {
    testWidgets('renders categories, updates live, and resets to defaults', (
      tester,
    ) async {
      final tempSupport = await tester.runAsync(
        () => Directory.systemTemp.createTemp('thudo_cache_ttl_widget_'),
      );
      addTearDown(
        () async => tester.runAsync(() => tempSupport!.delete(recursive: true)),
      );

      final fakeClient = _FakeCacheTtlThuKitClient();
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            thuKitSupportDirectoryProvider.overrideWithValue(
              () async => tempSupport!,
            ),
            thuKitClientProvider.overrideWith((ref) async => fakeClient),
          ],
          child: const MaterialApp(home: CacheTtlSettingsPage()),
        ),
      );
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 50)));
      await tester.pumpAndSettle();

      expect(find.text('缓存有效期设置'), findsOneWidget);
      expect(find.text('课表'), findsOneWidget);
      expect(find.text('成绩'), findsOneWidget);
      expect(find.text('考试安排'), findsOneWidget);

      Future<void> waitForCondition(bool Function() predicate) async {
        for (var i = 0; i < 100 && !predicate(); i++) {
          await tester.runAsync(
            () => Future<void>.delayed(const Duration(milliseconds: 10)),
          );
          await tester.pump();
        }
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 20)),
        );
        await tester.pumpAndSettle();
      }

      // Select 14天 for 课表 (scheduleSecs = 14 * 86400 = 1209600).
      final option14d = find.byKey(
        const ValueKey<String>('cache-ttl-option-schedule-1209600'),
      );
      await tester.ensureVisible(option14d);
      await tester.tap(option14d);
      await tester.pump();
      await waitForCondition(
        () => fakeClient.currentConfig.scheduleSecs == 14 * 24 * 3600,
      );

      expect(fakeClient.currentConfig.scheduleSecs, 14 * 24 * 3600);
      expect(find.text('当前 14天'), findsOneWidget);

      // Reset to defaults via header button.
      final resetButton = find.byKey(
        const ValueKey<String>('cache-ttl-reset-defaults-button'),
      );
      await tester.tap(resetButton);
      await tester.pump();
      await waitForCondition(
        () => fakeClient.currentConfig == defaultCacheTtlConfig,
      );

      expect(fakeClient.currentConfig, defaultCacheTtlConfig);
      expect(find.text('当前 7天（默认）'), findsWidgets);
      await tester.drag(find.byType(ListView), const Offset(0, 400));
      await tester.pumpAndSettle();
      expect(find.text('已恢复默认缓存有效期并立即生效'), findsOneWidget);
    });
  });
}
