import 'package:flutter_test/flutter_test.dart';
import 'package:thudo/core/refresh_policy.dart';
import 'package:thudo/core/service_data_sync.dart';

void main() {
  group('ServiceRefreshSpec & canonical specs', () {
    test('exposes expected specs across high, medium, low tiers and fallback',
        () {
      final coordinator = ServiceRefreshCoordinator();

      // High-frequency tier1Core
      expect(
        coordinator.specFor('overview'),
        const ServiceRefreshSpec(
          softTtl: Duration(minutes: 3),
          startupTier: StartupSyncTier.tier1Core,
          autoRefreshOnStartup: true,
        ),
      );
      expect(
        coordinator.specFor('thos'),
        const ServiceRefreshSpec(
          softTtl: Duration(minutes: 3),
          startupTier: StartupSyncTier.tier1Core,
          autoRefreshOnStartup: true,
        ),
      );

      // High-frequency tier2HighFreqCard
      expect(
        coordinator.specFor('laundry'),
        const ServiceRefreshSpec(
          softTtl: Duration(minutes: 3),
          startupTier: StartupSyncTier.tier2HighFreqCard,
          autoRefreshOnStartup: true,
        ),
      );
      expect(
        coordinator.specFor('library_traffic'),
        const ServiceRefreshSpec(
          softTtl: Duration(minutes: 2),
          startupTier: StartupSyncTier.tier2HighFreqCard,
          autoRefreshOnStartup: true,
        ),
      );
      expect(
        coordinator.specFor('tunet'),
        const ServiceRefreshSpec(
          softTtl: Duration(minutes: 3),
          startupTier: StartupSyncTier.tier2HighFreqCard,
          autoRefreshOnStartup: true,
        ),
      );
      for (final id in ['campus_card', 'electricity', 'usereg']) {
        expect(
          coordinator.specFor(id),
          const ServiceRefreshSpec(
            softTtl: Duration(minutes: 5),
            startupTier: StartupSyncTier.tier2HighFreqCard,
            autoRefreshOnStartup: true,
          ),
          reason: 'Expected 5m tier2HighFreqCard spec for $id',
        );
      }

      // Medium-frequency tier2HighFreqCard
      for (final id in ['info', 'learn_announcements', 'extra_services']) {
        expect(
          coordinator.specFor(id),
          const ServiceRefreshSpec(
            softTtl: Duration(minutes: 20),
            startupTier: StartupSyncTier.tier2HighFreqCard,
            autoRefreshOnStartup: true,
          ),
          reason: 'Expected 20m tier2HighFreqCard spec for $id',
        );
      }
      for (final id in ['hall', 'career']) {
        expect(
          coordinator.specFor(id),
          const ServiceRefreshSpec(
            softTtl: Duration(minutes: 30),
            startupTier: StartupSyncTier.tier2HighFreqCard,
            autoRefreshOnStartup: true,
          ),
          reason: 'Expected 30m tier2HighFreqCard spec for $id',
        );
      }

      // Low-frequency tier3IdlePrewarm (autoRefreshOnStartup: false)
      expect(
        coordinator.specFor('learn'),
        const ServiceRefreshSpec(
          softTtl: Duration(hours: 4),
          startupTier: StartupSyncTier.tier3IdlePrewarm,
          autoRefreshOnStartup: false,
        ),
      );
      for (final id in ['schedule', 'exams']) {
        expect(
          coordinator.specFor(id),
          const ServiceRefreshSpec(
            softTtl: Duration(hours: 6),
            startupTier: StartupSyncTier.tier3IdlePrewarm,
            autoRefreshOnStartup: false,
          ),
          reason: 'Expected 6h tier3IdlePrewarm spec for $id',
        );
      }
      expect(
        coordinator.specFor('grades'),
        const ServiceRefreshSpec(
          softTtl: Duration(hours: 8),
          startupTier: StartupSyncTier.tier3IdlePrewarm,
          autoRefreshOnStartup: false,
        ),
      );
      for (final id in ['library', 'classroom', 'campus_bus']) {
        expect(
          coordinator.specFor(id),
          const ServiceRefreshSpec(
            softTtl: Duration(hours: 12),
            startupTier: StartupSyncTier.tier3IdlePrewarm,
            autoRefreshOnStartup: false,
          ),
          reason: 'Expected 12h tier3IdlePrewarm spec for $id',
        );
      }

      // Unknown ID fallback
      expect(
        coordinator.specFor('custom_unregistered_service'),
        const ServiceRefreshSpec(
          softTtl: Duration(minutes: 15),
          startupTier: StartupSyncTier.tier2HighFreqCard,
          autoRefreshOnStartup: true,
        ),
      );
    });

    test('provides a stable singleton instance', () {
      expect(
        identical(
          ServiceRefreshCoordinator.instance,
          ServiceRefreshCoordinator.instance,
        ),
        isTrue,
      );
    });
  });

  group('Soft-TTL shouldAutoRefresh decisions', () {
    late DateTime now;
    late ServiceRefreshCoordinator coordinator;

    setUp(() {
      now = DateTime(2026, 12, 12, 12, 0, 0);
      coordinator = ServiceRefreshCoordinator(clock: () => now);
    });

    test('allows auto-refresh when observedAt is null and no success recorded',
        () {
      expect(coordinator.shouldAutoRefresh('overview'), isTrue);
      expect(coordinator.shouldAutoRefresh('info'), isTrue);
      expect(coordinator.shouldAutoRefresh('schedule'), isTrue);
      expect(coordinator.shouldAutoRefresh('unknown_service'), isTrue);
    });

    test('high-frequency services respect Soft-TTL boundary', () {
      // library_traffic: 2 minutes
      expect(
        coordinator.shouldAutoRefresh(
          'library_traffic',
          observedAt: now.subtract(const Duration(minutes: 1, seconds: 59)),
        ),
        isFalse,
      );
      expect(
        coordinator.shouldAutoRefresh(
          'library_traffic',
          observedAt: now.subtract(const Duration(minutes: 2)),
        ),
        isTrue,
      );

      // overview: 3 minutes
      expect(
        coordinator.shouldAutoRefresh(
          'overview',
          observedAt: now.subtract(const Duration(minutes: 2, seconds: 30)),
        ),
        isFalse,
      );
      expect(
        coordinator.shouldAutoRefresh(
          'overview',
          observedAt: now.subtract(const Duration(minutes: 3)),
        ),
        isTrue,
      );

      // campus_card: 5 minutes
      expect(
        coordinator.shouldAutoRefresh(
          'campus_card',
          observedAt: now.subtract(const Duration(minutes: 4, seconds: 59)),
        ),
        isFalse,
      );
      expect(
        coordinator.shouldAutoRefresh(
          'campus_card',
          observedAt: now.subtract(const Duration(minutes: 6)),
        ),
        isTrue,
      );
    });

    test('medium-frequency services respect Soft-TTL boundary', () {
      // info: 20 minutes
      expect(
        coordinator.shouldAutoRefresh(
          'info',
          observedAt: now.subtract(const Duration(minutes: 19, seconds: 59)),
        ),
        isFalse,
      );
      expect(
        coordinator.shouldAutoRefresh(
          'info',
          observedAt: now.subtract(const Duration(minutes: 20)),
        ),
        isTrue,
      );

      // hall: 30 minutes
      expect(
        coordinator.shouldAutoRefresh(
          'hall',
          observedAt: now.subtract(const Duration(minutes: 29)),
        ),
        isFalse,
      );
      expect(
        coordinator.shouldAutoRefresh(
          'hall',
          observedAt: now.subtract(const Duration(minutes: 31)),
        ),
        isTrue,
      );
    });

    test('low-frequency services respect Soft-TTL boundary', () {
      // learn: 4 hours
      expect(
        coordinator.shouldAutoRefresh(
          'learn',
          observedAt: now.subtract(const Duration(hours: 3, minutes: 59)),
        ),
        isFalse,
      );
      expect(
        coordinator.shouldAutoRefresh(
          'learn',
          observedAt: now.subtract(const Duration(hours: 4)),
        ),
        isTrue,
      );

      // grades: 8 hours
      expect(
        coordinator.shouldAutoRefresh(
          'grades',
          observedAt: now.subtract(const Duration(hours: 7, minutes: 30)),
        ),
        isFalse,
      );
      expect(
        coordinator.shouldAutoRefresh(
          'grades',
          observedAt: now.subtract(const Duration(hours: 8)),
        ),
        isTrue,
      );

      // library: 12 hours
      expect(
        coordinator.shouldAutoRefresh(
          'library',
          observedAt: now.subtract(const Duration(hours: 11, minutes: 59)),
        ),
        isFalse,
      );
      expect(
        coordinator.shouldAutoRefresh(
          'library',
          observedAt: now.subtract(const Duration(hours: 12)),
        ),
        isTrue,
      );
    });

    test('unknown service uses 15-minute fallback Soft-TTL', () {
      expect(
        coordinator.shouldAutoRefresh(
          'unknown_svc',
          observedAt: now.subtract(const Duration(minutes: 14, seconds: 59)),
        ),
        isFalse,
      );
      expect(
        coordinator.shouldAutoRefresh(
          'unknown_svc',
          observedAt: now.subtract(const Duration(minutes: 15)),
        ),
        isTrue,
      );
    });

    test('uses the most recent of observedAt and recorded lastSuccessAt', () {
      // Record a recent success 1 minute ago (overview softTtl is 3m)
      coordinator.recordSuccess(
        'overview',
        at: now.subtract(const Duration(minutes: 1)),
      );

      // Stale observedAt (10m ago) should still be skipped because lastSuccessAt is fresh
      expect(
        coordinator.shouldAutoRefresh(
          'overview',
          observedAt: now.subtract(const Duration(minutes: 10)),
        ),
        isFalse,
      );

      // Null observedAt also uses lastSuccessAt
      expect(coordinator.shouldAutoRefresh('overview'), isFalse);

      // Advance clock 2 minutes -> lastSuccessAt is now 3 minutes old
      now = now.add(const Duration(minutes: 2));
      expect(coordinator.shouldAutoRefresh('overview'), isTrue);

      // If caller supplies a fresher observedAt (30s ago), skip refresh
      expect(
        coordinator.shouldAutoRefresh(
          'overview',
          observedAt: now.subtract(const Duration(seconds: 30)),
        ),
        isFalse,
      );
    });
  });

  group('Exponential failure backoff', () {
    late DateTime now;
    late ServiceRefreshCoordinator coordinator;

    setUp(() {
      now = DateTime(2026, 12, 12, 12, 0, 0);
      coordinator = ServiceRefreshCoordinator(clock: () => now);
    });

    test('progresses 2m -> 5m -> 15m -> 15m across consecutive failures', () {
      expect(coordinator.isInBackoff('laundry'), isFalse);
      expect(coordinator.remainingBackoff('laundry'), isNull);

      // 1st failure: 2 minutes
      coordinator.recordFailure('laundry');
      expect(coordinator.isInBackoff('laundry'), isTrue);
      expect(
        coordinator.remainingBackoff('laundry'),
        const Duration(minutes: 2),
      );
      expect(coordinator.shouldAutoRefresh('laundry'), isFalse);

      // Advance 1m15s -> 45s remaining
      now = now.add(const Duration(minutes: 1, seconds: 15));
      expect(coordinator.isInBackoff('laundry'), isTrue);
      expect(
        coordinator.remainingBackoff('laundry'),
        const Duration(seconds: 45),
      );
      expect(coordinator.shouldAutoRefresh('laundry'), isFalse);

      // Advance 45s -> exact expiry
      now = now.add(const Duration(seconds: 45));
      expect(coordinator.isInBackoff('laundry'), isFalse);
      expect(coordinator.remainingBackoff('laundry'), isNull);
      expect(coordinator.shouldAutoRefresh('laundry'), isTrue);

      // 2nd consecutive failure: 5 minutes
      coordinator.recordFailure('laundry');
      expect(coordinator.isInBackoff('laundry'), isTrue);
      expect(
        coordinator.remainingBackoff('laundry'),
        const Duration(minutes: 5),
      );
      expect(coordinator.shouldAutoRefresh('laundry'), isFalse);

      // Expire 2nd backoff
      now = now.add(const Duration(minutes: 5));
      expect(coordinator.isInBackoff('laundry'), isFalse);
      expect(coordinator.remainingBackoff('laundry'), isNull);

      // 3rd consecutive failure: 15 minutes
      coordinator.recordFailure('laundry');
      expect(coordinator.isInBackoff('laundry'), isTrue);
      expect(
        coordinator.remainingBackoff('laundry'),
        const Duration(minutes: 15),
      );

      // Expire 3rd backoff
      now = now.add(const Duration(minutes: 15));
      expect(coordinator.isInBackoff('laundry'), isFalse);

      // 4th consecutive failure: still capped at 15 minutes
      coordinator.recordFailure('laundry');
      expect(coordinator.isInBackoff('laundry'), isTrue);
      expect(
        coordinator.remainingBackoff('laundry'),
        const Duration(minutes: 15),
      );
    });

    test('backoff is isolated per serviceId', () {
      coordinator.recordFailure('laundry');
      expect(coordinator.isInBackoff('laundry'), isTrue);
      expect(coordinator.isInBackoff('overview'), isFalse);
      expect(coordinator.shouldAutoRefresh('overview'), isTrue);
    });

    test('clearBackoff lifts cooldown and resets failure progression', () {
      coordinator.recordFailure('tunet');
      coordinator.recordFailure('tunet');
      expect(
        coordinator.remainingBackoff('tunet'),
        const Duration(minutes: 5),
      );

      // Manual refresh clears backoff
      coordinator.clearBackoff('tunet');
      expect(coordinator.isInBackoff('tunet'), isFalse);
      expect(coordinator.remainingBackoff('tunet'), isNull);
      expect(coordinator.shouldAutoRefresh('tunet'), isTrue);

      // Next failure starts back at 1st step (2 minutes)
      coordinator.recordFailure('tunet');
      expect(
        coordinator.remainingBackoff('tunet'),
        const Duration(minutes: 2),
      );
    });

    test('recordSuccess clears backoff, resets count, and records timestamp',
        () {
      coordinator.recordFailure('electricity');
      coordinator.recordFailure('electricity');
      expect(coordinator.isInBackoff('electricity'), isTrue);

      coordinator.recordSuccess('electricity');
      expect(coordinator.isInBackoff('electricity'), isFalse);
      expect(coordinator.remainingBackoff('electricity'), isNull);
      // Freshly succeeded -> within 5m softTtl -> shouldAutoRefresh is false
      expect(coordinator.shouldAutoRefresh('electricity'), isFalse);

      // After softTtl passes -> shouldAutoRefresh is true
      now = now.add(const Duration(minutes: 5));
      expect(coordinator.shouldAutoRefresh('electricity'), isTrue);

      // Subsequent failure starts back at 2m (1st failure)
      coordinator.recordFailure('electricity');
      expect(
        coordinator.remainingBackoff('electricity'),
        const Duration(minutes: 2),
      );
    });

    test('resetAll clears all backoff timers, failure counts, and timestamps',
        () {
      coordinator.recordFailure('laundry');
      coordinator.recordFailure('laundry');
      coordinator.recordSuccess('overview');

      expect(coordinator.isInBackoff('laundry'), isTrue);
      expect(coordinator.shouldAutoRefresh('overview'), isFalse);

      coordinator.resetAll();

      expect(coordinator.isInBackoff('laundry'), isFalse);
      expect(coordinator.remainingBackoff('laundry'), isNull);
      expect(coordinator.shouldAutoRefresh('laundry'), isTrue);
      expect(coordinator.shouldAutoRefresh('overview'), isTrue);

      // Next failure after resetAll starts at 2m again
      coordinator.recordFailure('laundry');
      expect(
        coordinator.remainingBackoff('laundry'),
        const Duration(minutes: 2),
      );
    });
  });

  group('Staged startup delays', () {
    test('returns expected delay for all 3 StartupSyncTier levels', () {
      final coordinator = ServiceRefreshCoordinator();

      // tier1Core -> 200ms
      expect(
        coordinator.startupDelayFor('overview'),
        const Duration(milliseconds: 200),
      );
      expect(
        coordinator.startupDelayFor('thos'),
        const Duration(milliseconds: 200),
      );

      // tier2HighFreqCard -> 600ms
      for (final id in [
        'laundry',
        'library_traffic',
        'tunet',
        'campus_card',
        'electricity',
        'usereg',
        'info',
        'learn_announcements',
        'hall',
        'career',
        'extra_services',
        'unknown_service',
      ]) {
        expect(
          coordinator.startupDelayFor(id),
          const Duration(milliseconds: 600),
          reason: 'Expected 600ms tier2HighFreqCard delay for $id',
        );
      }

      // tier3IdlePrewarm -> 2000ms
      for (final id in [
        'learn',
        'schedule',
        'exams',
        'grades',
        'library',
        'classroom',
        'campus_bus',
        'electricity_history',
        'cloud',
      ]) {
        expect(
          coordinator.startupDelayFor(id),
          const Duration(milliseconds: 2000),
          reason: 'Expected 2000ms tier3IdlePrewarm delay for $id',
        );
      }
    });
  });

  group('shouldRevalidateCached', () {
    test('skips live revalidation for fresh ready caches within Soft-TTL', () {
      final now = DateTime.utc(2026, 12, 14, 10, 0);
      final coordinator = ServiceRefreshCoordinator(clock: () => now);
      final tenMinutesAgo = now.subtract(const Duration(minutes: 10));

      expect(
        coordinator.shouldRevalidateCached(
          'schedule',
          status: 'ready',
          generatedAt: tenMinutesAgo.toIso8601String(),
        ),
        isFalse,
      );
      expect(
        coordinator.shouldRevalidateCached(
          'learn',
          status: 'ready',
          generatedAt: tenMinutesAgo.toIso8601String(),
        ),
        isFalse,
      );
      expect(
        coordinator.shouldRevalidateCached(
          'grades',
          status: 'ready',
          generatedAt: tenMinutesAgo.toIso8601String(),
        ),
        isFalse,
      );
    });

    test('triggers revalidation when status is stale or Soft-TTL expired, unless in backoff', () {
      final now = DateTime.utc(2026, 12, 14, 10, 0);
      final coordinator = ServiceRefreshCoordinator(clock: () => now);
      final oneMinuteAgo = now.subtract(const Duration(minutes: 1));
      final sevenHoursAgo = now.subtract(const Duration(hours: 7));

      expect(
        coordinator.shouldRevalidateCached(
          'schedule',
          status: 'stale',
          generatedAt: oneMinuteAgo.toIso8601String(),
        ),
        isTrue,
      );
      expect(
        coordinator.shouldRevalidateCached(
          'schedule',
          status: 'ready',
          generatedAt: sevenHoursAgo.toIso8601String(),
        ),
        isTrue,
      );

      coordinator.recordFailure('schedule');
      expect(
        coordinator.shouldRevalidateCached(
          'schedule',
          status: 'stale',
          generatedAt: sevenHoursAgo.toIso8601String(),
        ),
        isFalse,
      );
    });

    test('forces revalidation for any non-ready status unless in backoff', () {
      final now = DateTime.utc(2026, 12, 14, 10, 0);
      final coordinator = ServiceRefreshCoordinator(clock: () => now);
      final oneMinuteAgo = now.subtract(const Duration(minutes: 1));

      for (final status in ['stale', 'partial', 'degraded', 'error', '']) {
        expect(
          coordinator.shouldRevalidateCached(
            'schedule',
            status: status,
            generatedAt: oneMinuteAgo.toIso8601String(),
          ),
          isTrue,
          reason: 'Expected status="$status" to force revalidation',
        );
      }

      expect(
        coordinator.shouldRevalidateCached(
          'schedule',
          status: ' READY ',
          generatedAt: oneMinuteAgo.toIso8601String(),
        ),
        isFalse,
      );
      expect(
        coordinator.shouldRevalidateCached(
          'schedule',
          status: null,
          generatedAt: oneMinuteAgo.toIso8601String(),
        ),
        isFalse,
      );
    });
  });

  group('Startup autoRefreshOnStartup enforcement', () {
    test('shouldAutoRefreshOnStartup blocks tier3 services when cached data exists', () {
      final now = DateTime.utc(2026, 12, 29, 10, 0);
      final coordinator = ServiceRefreshCoordinator(clock: () => now);
      final tenHoursAgo = now.subtract(const Duration(hours: 10));

      for (final id in ['learn', 'schedule', 'exams', 'grades', 'classroom', 'library']) {
        expect(
          coordinator.shouldAutoRefreshOnStartup(id, observedAt: tenHoursAgo),
          isFalse,
          reason: 'Startup should not auto-refresh tier3 service $id when cache exists',
        );
        expect(
          coordinator.shouldRevalidateCached(
            id,
            status: 'ready',
            generatedAt: tenHoursAgo.toIso8601String(),
            startup: true,
          ),
          isFalse,
          reason: 'Startup shouldRevalidateCached must honor autoRefreshOnStartup=false for $id',
        );
        // Explicit stale status still triggers background revalidation unless backed off.
        expect(
          coordinator.shouldRevalidateCached(
            id,
            status: 'stale',
            generatedAt: tenHoursAgo.toIso8601String(),
            startup: true,
          ),
          isTrue,
          reason: 'Explicitly stale cache should still revalidate on startup for $id',
        );
      }

      // High-frequency services with autoRefreshOnStartup=true still refresh once past softTtl.
      final tenMinutesAgo = now.subtract(const Duration(minutes: 10));
      final oneMinuteAgo = now.subtract(const Duration(minutes: 1));
      expect(
        coordinator.shouldAutoRefreshOnStartup('campus_card', observedAt: oneMinuteAgo),
        isFalse,
      );
      expect(
        coordinator.shouldAutoRefreshOnStartup('campus_card', observedAt: tenMinutesAgo),
        isTrue,
      );
      expect(
        coordinator.shouldAutoRefreshOnStartup('overview', observedAt: oneMinuteAgo),
        isFalse,
      );
      expect(
        coordinator.shouldAutoRefreshOnStartup('overview', observedAt: tenMinutesAgo),
        isTrue,
      );
    });
  });

  group('Service ID alias normalization', () {
    test('aliases share canonical specs, timestamps, and backoff state', () {
      var now = DateTime.utc(2026, 12, 15, 10, 0);
      final coordinator = ServiceRefreshCoordinator(clock: () => now);

      const aliases = <String, String>{
        'extra_library_traffic': 'library_traffic',
        'extra_cloud': 'cloud',
        'extra_hall': 'hall',
        'extra_career': 'career',
        'extra_bus': 'campus_bus',
        'registrar': 'grades',
      };

      for (final entry in aliases.entries) {
        expect(
          coordinator.specFor(entry.key),
          coordinator.specFor(entry.value),
          reason: '${entry.key} should match canonical spec ${entry.value}',
        );
      }

      // Recording success via alias suppresses auto-refresh on canonical key.
      coordinator.recordSuccess('extra_library_traffic', at: now);
      expect(coordinator.shouldAutoRefresh('library_traffic'), isFalse);
      expect(coordinator.shouldAutoRefresh('extra_library_traffic'), isFalse);

      // Recording failure via canonical key applies backoff to alias.
      coordinator.recordFailure('grades');
      expect(coordinator.isInBackoff('registrar'), isTrue);
      coordinator.clearBackoff('registrar');
      expect(coordinator.isInBackoff('grades'), isFalse);

      // resetAll clears aliased state too.
      coordinator.resetAll();
      expect(coordinator.shouldAutoRefresh('library_traffic'), isTrue);
    });

    test('ServiceDataSyncBus shares canonical service-ID normalization with aliases', () {
      final bus = ServiceDataSyncBus();
      var notifications = 0;
      bus.addListener(() => notifications++);

      expect(normalizeServiceSyncId('extra_hall'), 'hall');
      expect(normalizeServiceSyncId('extra_bus'), 'campus_bus');
      expect(normalizeServiceSyncId('registrar'), 'grades');
      expect(normalizeServiceSyncId('  extra_career  '), 'career');

      bus.notifyUpdated('extra_hall');
      expect(bus.revisionOf('hall'), 1);
      expect(bus.revisionOf('extra_hall'), 1);
      expect(notifications, 1);

      bus.notifyUpdated('hall');
      expect(bus.revisionOf('extra_hall'), 2);
      expect(notifications, 2);

      // notifyMany deduplicates canonical keys in a single pass.
      bus.notifyMany(['extra_bus', 'campus_bus', 'registrar', 'grades']);
      expect(bus.revisionOf('campus_bus'), 1);
      expect(bus.revisionOf('extra_bus'), 1);
      expect(bus.revisionOf('grades'), 1);
      expect(bus.revisionOf('registrar'), 1);
      expect(notifications, 3);
    });
  });
}
