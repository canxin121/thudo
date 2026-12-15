import 'dart:async';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:thudo/core/core.dart';
import 'package:thudo/core/refresh_policy.dart';
import 'package:thudo/data/experience_preferences.dart';
import 'package:thudo/data/service_glance_cache.dart';
import 'package:thudo/features/overview/widgets/service_glance_preview.dart';
import 'package:thudo/features/services/widgets/service_card.dart';

void main() {
  test('ServiceGlanceCacheStore persists and restores glance data per account', () async {
    final tempDir = await Directory.systemTemp.createTemp('thudo_glance_cache_');
    addTearDown(() async {
      if (await tempDir.exists()) {
        await tempDir.delete(recursive: true);
      }
    });

    final writer = ServiceGlanceCacheStore(cacheDirResolver: () async => tempDir);
    const sample = ServiceGlanceData(
      headline: '¥42.50',
      detail: '紫荆 1 号楼 301',
      source: 'live',
      status: 'ready',
      generatedAt: '2026-12-15T01:50:00Z',
      visualSpec: GlanceThresholdBarSpec(
        value: 42.5,
        maxValue: 100.0,
        warningThreshold: 20.0,
        cautionThreshold: 50.0,
        isWarning: false,
      ),
    );

    await writer.write(account: 'alice', serviceId: 'electricity', data: sample);
    expect(
      writer.peekSync(account: 'alice', serviceId: 'electricity')?.source,
      'cache',
    );
    expect(
      writer.peekSync(account: 'bob', serviceId: 'electricity'),
      isNull,
    );

    // Cold restart with a fresh store instance reads from disk.
    final reader = ServiceGlanceCacheStore(cacheDirResolver: () async => tempDir);
    final restored = await reader.read(account: 'alice', serviceId: 'electricity');
    expect(restored, isNotNull);
    expect(restored!.headline, '¥42.50');
    expect(restored.detail, '紫荆 1 号楼 301');
    expect(restored.source, 'cache');
    expect(restored.visualSpec, isA<GlanceThresholdBarSpec>());
  });

  testWidgets(
    'ServiceGlancePreview renders stale cache immediately with red top-right badge and updates to fresh live pill',
    (tester) async {
      ServiceGlanceCacheStore.instance.clearMemory();
      final liveCompleter = Completer<ServiceGlanceData>();
      final coordinator = ServiceRefreshCoordinator(
        clock: () => DateTime.utc(2026, 12, 15, 3, 0),
      );

      final staleCache = ServiceGlanceData(
        headline: '¥18.00',
        detail: '校园卡余额',
        source: 'cache',
        status: 'stale',
        generatedAt: DateTime.utc(2026, 12, 14, 17, 50).toIso8601String(),
      );

      await tester.pumpWidget(
        MaterialApp(
          theme: ThudoTheme.dark(),
          home: Scaffold(
            body: SizedBox(
              width: 320,
              child: ServiceCardHeaderContext(
                title: '校园卡',
                icon: Icons.credit_card,
                accent: Colors.blue,
                compact: false,
                child: ServiceGlancePreview(
                  serviceId: 'campus_card',
                  enabled: true,
                  refreshCoordinator: coordinator,
                  peek: (_) async => staleCache,
                  load: (_) => liveCompleter.future,
                  refresh: (_) => liveCompleter.future,
                ),
              ),
            ),
          ),
        ),
      );

      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));

      // Cached headline renders immediately (no skeleton blocking it).
      expect(find.text('¥18.00'), findsOneWidget);
      expect(find.byType(ThudoGlanceCardSkeleton), findsNothing);

      // Top-right header tools contain a prominent red stale pill.
      final stalePillFinder = find.descendant(
        of: find.byType(ThudoCardHeaderTools),
        matching: find.byType(ThudoCardHeaderStatusPill),
      );
      expect(stalePillFinder, findsOneWidget);
      final stalePill = tester.widget<ThudoCardHeaderStatusPill>(stalePillFinder);
      expect(stalePill.isStale, isTrue);
      expect(stalePill.label, contains('过期'));

      // Complete live refresh -> pill turns non-stale live.
      liveCompleter.complete(
        ServiceGlanceData(
          headline: '¥68.00',
          detail: '校园卡余额',
          source: 'live',
          status: 'ready',
          generatedAt: DateTime.utc(2026, 12, 15, 3, 0).toIso8601String(),
        ),
      );
      await tester.pump(const Duration(seconds: 2));
      await tester.pumpAndSettle();

      expect(find.text('¥68.00'), findsOneWidget);
      final freshPill = tester.widget<ThudoCardHeaderStatusPill>(stalePillFinder);
      expect(freshPill.isStale, isFalse);
      expect(freshPill.label, contains('在线'));
    },
  );

  testWidgets(
    'ServiceGlancePreview revalidates a cached payload marked stale even when observedAt is within softTtl',
    (tester) async {
      final now = DateTime.utc(2026, 12, 15, 3, 0);
      final coordinator = ServiceRefreshCoordinator(clock: () => now);
      var refreshCalls = 0;

      // generatedAt is only 1 minute ago (well inside campus_card's softTtl),
      // yet Rust marked status == 'stale'. Revalidation must still run.
      final recentButStale = ServiceGlanceData(
        headline: '¥22.00',
        detail: '校园卡余额',
        source: 'cache',
        status: 'stale',
        generatedAt: now.subtract(const Duration(minutes: 1)).toIso8601String(),
      );

      await tester.pumpWidget(
        MaterialApp(
          theme: ThudoTheme.dark(),
          home: Scaffold(
            body: SizedBox(
              width: 320,
              child: ServiceCardHeaderContext(
                title: '校园卡',
                icon: Icons.credit_card,
                accent: Colors.blue,
                compact: false,
                child: ServiceGlancePreview(
                  serviceId: 'campus_card',
                  enabled: true,
                  refreshCoordinator: coordinator,
                  load: (_) async => recentButStale,
                  refresh: (_) async {
                    refreshCalls++;
                    return ServiceGlanceData(
                      headline: '¥99.00',
                      detail: '校园卡余额',
                      source: 'live',
                      status: 'ready',
                      generatedAt: now.toIso8601String(),
                    );
                  },
                ),
              ),
            ),
          ),
        ),
      );

      await tester.pump();
      await tester.pump(const Duration(seconds: 2));
      await tester.pumpAndSettle();

      expect(refreshCalls, 1);
      expect(find.text('¥99.00'), findsOneWidget);
    },
  );

  testWidgets(
    'ServiceGlancePreview normalizes usereg zero-balance cache to traffic usage without warning pill',
    (tester) async {
      final now = DateTime.utc(2026, 12, 15, 8, 0);
      final coordinator = ServiceRefreshCoordinator(clock: () => now);

      // Legacy cached payload saved before removing balance-0 warnings.
      final legacyZeroBalance = ServiceGlanceData(
        headline: '余额 0.00',
        detail: '学生 · 已用 120.747G',
        source: 'cache',
        status: 'ready',
        generatedAt: now.toIso8601String(),
        visualSpec: const GlanceThresholdBarSpec(
          value: 0.0,
          maxValue: 50.0,
          warningThreshold: 10.0,
          isWarning: true,
        ),
      );

      await tester.pumpWidget(
        MaterialApp(
          theme: ThudoTheme.dark(),
          home: Scaffold(
            body: SizedBox(
              width: 320,
              child: ServiceCardHeaderContext(
                title: '网络自助',
                icon: Icons.verified_user_outlined,
                accent: Colors.teal,
                compact: false,
                child: ServiceGlancePreview(
                  serviceId: 'usereg',
                  enabled: true,
                  refreshCoordinator: coordinator,
                  peek: (_) async => legacyZeroBalance,
                  load: (_) async => legacyZeroBalance,
                ),
              ),
            ),
          ),
        ),
      );

      await tester.pump();
      await tester.pump(const Duration(milliseconds: 200));

      expect(find.text('已用 120.75 GB'), findsOneWidget);
      expect(find.text('学生'), findsOneWidget);
      expect(find.text('校园网免费'), findsOneWidget);
      expect(find.textContaining('余额 0.00'), findsNothing);
      expect(find.text('预警'), findsNothing);
      expect(tester.takeException(), isNull);
    },
  );
}
