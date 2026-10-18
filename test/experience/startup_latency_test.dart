import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shuimuli/app.dart';
import 'package:shuimuli/data/campus_runtime.dart';
import 'package:shuimuli/data/overview_repository.dart';
import 'package:shuimuli/features/overview/overview_data.dart';
import 'package:shuimuli/features/shell/app_loading_state.dart';
import 'package:shuimuli/state/campus_auth_controller.dart';
import 'package:shuimuli/state/overview_controller.dart';
import 'session_recovery_reference_test.dart' as fixtures;

class LocalGateway extends fixtures.RecoveryGateway
    implements LocalSessionHydrationRuntimeGateway {
  int localReads = 0;
  @override
  Future<CampusRuntimeStatus> hydrateLocalSession() async {
    localReads++;
    return snapshot();
  }
}

class CachedRepository extends OverviewRepository {
  int cacheReads = 0;
  @override
  Future<OverviewData?> loadCached() async {
    cacheReads++;
    return const OverviewData(
      source: OverviewSource.cache,
      greeting: '缓存中的课程先显示',
    );
  }

  @override
  Future<OverviewData> load() async =>
      throw StateError('should not replace a verified local snapshot');
}

Future<ProviderContainer> mount(
  WidgetTester tester,
  LocalGateway gateway,
  CachedRepository repository,
) async {
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        campusRuntimeProvider.overrideWith((ref) async => gateway),
        overviewRepositoryProvider.overrideWithValue(repository),
      ],
      child: const ShuimuliApp(),
    ),
  );
  await tester.pump();
  await tester.pump();
  return ProviderScope.containerOf(
    tester.element(find.byType(ShuimuliApp)),
    listen: false,
  );
}

void main() {
  testWidgets(
    'experience latency cached first screen does not wait for online session recovery',
    (tester) async {
      final gateway = LocalGateway()..pause = Completer<void>();
      final repository = CachedRepository();
      final container = await mount(tester, gateway, repository);
      expect(container.read(campusAuthProvider).hasValue, isTrue);
      expect(gateway.localReads, 1);
      expect(repository.cacheReads, 1);
      expect(
        container.read(overviewProvider).requireValue.source,
        OverviewSource.cache,
      );
      // Let the cache Future's completed provider value paint. The online
      // recovery future is still blocked, and its 150ms deferral has not run.
      await tester.pump(const Duration(milliseconds: 16));
      await tester.pump(const Duration(milliseconds: 16));
      expect(find.textContaining('缓存中的课程先显示'), findsOneWidget);
      expect(find.byType(ShuimuliLoadingState), findsNothing);
      expect(gateway.reconciliations, 0);
      await tester.pump(const Duration(milliseconds: 200));
      await tester.pump();
      expect(gateway.reconciliations, 1);
      expect(find.textContaining('缓存中的课程先显示'), findsOneWidget);
      gateway.pause!.complete();
      await tester.pump();
      await tester.pump();
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets(
    'experience latency logout before deferred recovery prevents credential work',
    (tester) async {
      final gateway = LocalGateway();
      final container = await mount(tester, gateway, CachedRepository());
      await container.read(campusAuthProvider.notifier).logout();
      await tester.pump(const Duration(seconds: 1));
      expect(gateway.reconciliations, 0);
      expect(gateway.logins, 0);
      expect(
        container.read(campusAuthProvider).requireValue.phase,
        CampusAuthPhase.signedOut,
      );
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets(
    'experience latency recovery is performed once after local hydration and preserves retry policy',
    (tester) async {
      final gateway = LocalGateway();
      final container = await mount(tester, gateway, CachedRepository());
      await tester.pump(const Duration(milliseconds: 200));
      await tester.pump();
      await tester.pump();
      expect(gateway.reconciliations, 1);
      expect(
        container
            .read(campusAuthProvider)
            .requireValue
            .sessionRecoveryScheduled,
        isTrue,
      );
      await tester.pump(const Duration(seconds: 30));
      expect(gateway.reconciliations, 1);
      expect(gateway.codeSends, 0);
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets(
    'experience latency background cancels initial probe and foreground safely resumes',
    (tester) async {
      final gateway = LocalGateway();
      await mount(tester, gateway, CachedRepository());
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
      await tester.pump(const Duration(seconds: 1));
      expect(gateway.reconciliations, 0);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pump();
      await tester.pump();
      expect(gateway.reconciliations, 1);
      expect(gateway.logins, 0);
      await tester.pumpWidget(const SizedBox());
    },
  );
}
