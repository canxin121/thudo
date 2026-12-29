import 'package:flutter/foundation.dart';

import 'service_data_sync.dart';

/// Staged startup synchronization tier controlling when a service begins
/// background refresh relative to app launch.
enum StartupSyncTier {
  tier1Core,
  tier2HighFreqCard,
  tier3IdlePrewarm,
}

/// Canonical refresh specification for a single campus service.
@immutable
class ServiceRefreshSpec {
  const ServiceRefreshSpec({
    required this.softTtl,
    required this.startupTier,
    required this.autoRefreshOnStartup,
  });

  /// Minimum cache age before automatic background refresh runs.
  /// Manual refresh ALWAYS bypasses this threshold.
  final Duration softTtl;

  /// Startup scheduling tier determining staged delay on launch.
  final StartupSyncTier startupTier;

  /// Whether this service should automatically trigger a background refresh
  /// during startup (still subject to [softTtl] and failure backoff).
  final bool autoRefreshOnStartup;

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is ServiceRefreshSpec &&
        other.softTtl == softTtl &&
        other.startupTier == startupTier &&
        other.autoRefreshOnStartup == autoRefreshOnStartup;
  }

  @override
  int get hashCode => Object.hash(softTtl, startupTier, autoRefreshOnStartup);

  @override
  String toString() =>
      'ServiceRefreshSpec(softTtl: $softTtl, startupTier: $startupTier, '
      'autoRefreshOnStartup: $autoRefreshOnStartup)';
}

/// Adaptive Refresh Soft-TTL, Failure Backoff, and Staged Startup Policy engine.
class ServiceRefreshCoordinator {
  ServiceRefreshCoordinator({DateTime Function()? clock})
      : _clock = clock ?? DateTime.now;

  /// Shared singleton instance used across the application.
  static final ServiceRefreshCoordinator instance = ServiceRefreshCoordinator();

  /// Fallback specification for unregistered or dynamic service IDs.
  static const ServiceRefreshSpec defaultSpec = ServiceRefreshSpec(
    softTtl: Duration(minutes: 15),
    startupTier: StartupSyncTier.tier2HighFreqCard,
    autoRefreshOnStartup: true,
  );

  static const Duration _tier1Delay = Duration(milliseconds: 200);
  static const Duration _tier2Delay = Duration(milliseconds: 600);
  static const Duration _tier3Delay = Duration(milliseconds: 2000);

  static const Duration _backoffFirst = Duration(minutes: 2);
  static const Duration _backoffSecond = Duration(minutes: 5);
  static const Duration _backoffThirdPlus = Duration(minutes: 15);

  /// Built-in canonical Soft-TTL & Startup Tier specs keyed by service ID.
  static const Map<String, ServiceRefreshSpec> specs = {
    // High-frequency (tier1Core / tier2HighFreqCard, autoRefreshOnStartup: true)
    'overview': ServiceRefreshSpec(
      softTtl: Duration(minutes: 3),
      startupTier: StartupSyncTier.tier1Core,
      autoRefreshOnStartup: true,
    ),
    'thos': ServiceRefreshSpec(
      softTtl: Duration(minutes: 3),
      startupTier: StartupSyncTier.tier1Core,
      autoRefreshOnStartup: true,
    ),
    'laundry': ServiceRefreshSpec(
      softTtl: Duration(minutes: 3),
      startupTier: StartupSyncTier.tier2HighFreqCard,
      autoRefreshOnStartup: true,
    ),
    'library_traffic': ServiceRefreshSpec(
      softTtl: Duration(minutes: 2),
      startupTier: StartupSyncTier.tier2HighFreqCard,
      autoRefreshOnStartup: true,
    ),
    'tunet': ServiceRefreshSpec(
      softTtl: Duration(minutes: 3),
      startupTier: StartupSyncTier.tier2HighFreqCard,
      autoRefreshOnStartup: true,
    ),
    'campus_card': ServiceRefreshSpec(
      softTtl: Duration(minutes: 5),
      startupTier: StartupSyncTier.tier2HighFreqCard,
      autoRefreshOnStartup: true,
    ),
    'campus_card_transactions': ServiceRefreshSpec(
      softTtl: Duration(minutes: 15),
      startupTier: StartupSyncTier.tier2HighFreqCard,
      autoRefreshOnStartup: false,
    ),
    'electricity': ServiceRefreshSpec(
      softTtl: Duration(minutes: 5),
      startupTier: StartupSyncTier.tier2HighFreqCard,
      autoRefreshOnStartup: true,
    ),
    'electricity_history': ServiceRefreshSpec(
      softTtl: Duration(hours: 2),
      startupTier: StartupSyncTier.tier3IdlePrewarm,
      autoRefreshOnStartup: false,
    ),
    'usereg': ServiceRefreshSpec(
      softTtl: Duration(minutes: 5),
      startupTier: StartupSyncTier.tier2HighFreqCard,
      autoRefreshOnStartup: true,
    ),

    // Medium-frequency (tier2HighFreqCard, autoRefreshOnStartup: true)
    'info': ServiceRefreshSpec(
      softTtl: Duration(minutes: 20),
      startupTier: StartupSyncTier.tier2HighFreqCard,
      autoRefreshOnStartup: true,
    ),
    'learn_announcements': ServiceRefreshSpec(
      softTtl: Duration(minutes: 20),
      startupTier: StartupSyncTier.tier2HighFreqCard,
      autoRefreshOnStartup: true,
    ),
    'hall': ServiceRefreshSpec(
      softTtl: Duration(minutes: 30),
      startupTier: StartupSyncTier.tier2HighFreqCard,
      autoRefreshOnStartup: true,
    ),
    'career': ServiceRefreshSpec(
      softTtl: Duration(minutes: 30),
      startupTier: StartupSyncTier.tier2HighFreqCard,
      autoRefreshOnStartup: true,
    ),
    'extra_services': ServiceRefreshSpec(
      softTtl: Duration(minutes: 20),
      startupTier: StartupSyncTier.tier2HighFreqCard,
      autoRefreshOnStartup: true,
    ),

    // Low-frequency (tier3IdlePrewarm, autoRefreshOnStartup: false)
    'learn': ServiceRefreshSpec(
      softTtl: Duration(hours: 4),
      startupTier: StartupSyncTier.tier3IdlePrewarm,
      autoRefreshOnStartup: false,
    ),
    'schedule': ServiceRefreshSpec(
      softTtl: Duration(hours: 6),
      startupTier: StartupSyncTier.tier3IdlePrewarm,
      autoRefreshOnStartup: false,
    ),
    'exams': ServiceRefreshSpec(
      softTtl: Duration(hours: 6),
      startupTier: StartupSyncTier.tier3IdlePrewarm,
      autoRefreshOnStartup: false,
    ),
    'grades': ServiceRefreshSpec(
      softTtl: Duration(hours: 8),
      startupTier: StartupSyncTier.tier3IdlePrewarm,
      autoRefreshOnStartup: false,
    ),
    'library': ServiceRefreshSpec(
      softTtl: Duration(hours: 12),
      startupTier: StartupSyncTier.tier3IdlePrewarm,
      autoRefreshOnStartup: false,
    ),
    'classroom': ServiceRefreshSpec(
      softTtl: Duration(hours: 12),
      startupTier: StartupSyncTier.tier3IdlePrewarm,
      autoRefreshOnStartup: false,
    ),
    'campus_bus': ServiceRefreshSpec(
      softTtl: Duration(hours: 12),
      startupTier: StartupSyncTier.tier3IdlePrewarm,
      autoRefreshOnStartup: false,
    ),
    'cloud': ServiceRefreshSpec(
      softTtl: Duration(hours: 12),
      startupTier: StartupSyncTier.tier3IdlePrewarm,
      autoRefreshOnStartup: false,
    ),
  };

  static String _canonicalKey(String serviceId) =>
      normalizeServiceSyncId(serviceId);

  final DateTime Function() _clock;
  final Map<String, int> _failureCounts = <String, int>{};
  final Map<String, DateTime> _backoffUntil = <String, DateTime>{};
  final Map<String, DateTime> _lastSuccessAt = <String, DateTime>{};
  final Map<String, Duration> _userSoftTtlOverrides = <String, Duration>{};
  final Map<String, bool> _userAutoRefreshOverrides = <String, bool>{};

  /// Applies user-configured per-service Soft-TTL and startup auto-refresh
  /// overrides so the Flutter refresh coordinator stays synchronized with
  /// the user's cache policy settings.
  void applyUserOverrides({
    Map<String, Duration> softTtlOverrides = const <String, Duration>{},
    Map<String, bool> autoRefreshOverrides = const <String, bool>{},
  }) {
    _userSoftTtlOverrides
      ..clear()
      ..addAll({
        for (final entry in softTtlOverrides.entries)
          _canonicalKey(entry.key): entry.value,
      });
    _userAutoRefreshOverrides
      ..clear()
      ..addAll({
        for (final entry in autoRefreshOverrides.entries)
          _canonicalKey(entry.key): entry.value,
      });
  }

  /// Clears all user-configured overrides and reverts to built-in defaults.
  void clearUserOverrides() {
    _userSoftTtlOverrides.clear();
    _userAutoRefreshOverrides.clear();
  }

  /// Returns the effective [ServiceRefreshSpec] for [serviceId], applying any
  /// user-configured Soft-TTL or startup auto-refresh override on top of [specs].
  ServiceRefreshSpec specFor(String serviceId) {
    final key = _canonicalKey(serviceId);
    final base = specs[key] ?? defaultSpec;
    final softOverride = _userSoftTtlOverrides[key];
    final autoOverride = _userAutoRefreshOverrides[key];
    if (softOverride == null && autoOverride == null) {
      return base;
    }
    return ServiceRefreshSpec(
      softTtl: softOverride ?? base.softTtl,
      startupTier: base.startupTier,
      autoRefreshOnStartup: autoOverride ?? base.autoRefreshOnStartup,
    );
  }

  /// Records a failed refresh attempt for [serviceId], incrementing the
  /// consecutive failure counter and setting exponential backoff cooldown:
  /// 1st = 2 min, 2nd = 5 min, 3rd+ = 15 min.
  void recordFailure(String serviceId) {
    final key = _canonicalKey(serviceId);
    final failures = (_failureCounts[key] ?? 0) + 1;
    _failureCounts[key] = failures;

    final Duration cooldown;
    if (failures == 1) {
      cooldown = _backoffFirst;
    } else if (failures == 2) {
      cooldown = _backoffSecond;
    } else {
      cooldown = _backoffThirdPlus;
    }
    _backoffUntil[key] = _clock().add(cooldown);
  }

  /// Records a successful refresh for [serviceId], resetting failure count and
  /// backoff cooldown, and storing the observation timestamp.
  void recordSuccess(String serviceId, {DateTime? at}) {
    final key = _canonicalKey(serviceId);
    _failureCounts.remove(key);
    _backoffUntil.remove(key);
    _lastSuccessAt[key] = at ?? _clock();
  }

  /// Clears failure cooldown and consecutive failure count for [serviceId].
  /// Called when the user manually triggers a refresh.
  void clearBackoff(String serviceId) {
    final key = _canonicalKey(serviceId);
    _failureCounts.remove(key);
    _backoffUntil.remove(key);
  }

  /// Clears all backoff and observation state (e.g. on account switch/logout).
  void resetAll() {
    _failureCounts.clear();
    _backoffUntil.clear();
    _lastSuccessAt.clear();
  }

  /// Returns the remaining backoff duration for [serviceId], or `null` if no
  /// active cooldown applies.
  Duration? remainingBackoff(String serviceId) {
    final key = _canonicalKey(serviceId);
    final until = _backoffUntil[key];
    if (until == null) return null;

    final remaining = until.difference(_clock());
    if (remaining <= Duration.zero) {
      _backoffUntil.remove(key);
      return null;
    }
    return remaining;
  }

  /// Whether [serviceId] is currently in a failure backoff cooldown window.
  bool isInBackoff(String serviceId) => remainingBackoff(serviceId) != null;

  /// Determines whether an automatic background refresh should run for
  /// [serviceId] given an optional cache [observedAt] timestamp.
  ///
  /// - Returns `false` while [isInBackoff] is `true`.
  /// - Compares against the most recent of [observedAt] and the coordinator's
  ///   last recorded success timestamp.
  /// - Returns `true` when no observation timestamp is known.
  /// - Returns `true` iff elapsed time is at least `specFor(serviceId).softTtl`.
  bool shouldAutoRefresh(String serviceId, {DateTime? observedAt}) {
    final key = _canonicalKey(serviceId);
    if (isInBackoff(key)) {
      return false;
    }

    final lastSuccess = _lastSuccessAt[key];
    final DateTime? effectiveObservedAt;
    if (observedAt != null && lastSuccess != null) {
      effectiveObservedAt =
          observedAt.isAfter(lastSuccess) ? observedAt : lastSuccess;
    } else {
      effectiveObservedAt = observedAt ?? lastSuccess;
    }

    if (effectiveObservedAt == null) {
      return true;
    }

    return _clock().difference(effectiveObservedAt) >= specFor(key).softTtl;
  }

  /// Determines whether a cached response returned by Rust should trigger an
  /// automatic background live refresh.
  ///
  /// - Returns `false` while [isInBackoff] is `true`.
  /// - Always returns `true` when [status] is provided and is not `'ready'`
  ///   (e.g. `'stale'`, `'partial'`, `'degraded'`, or `'error'`).
  /// - Otherwise delegates to [shouldAutoRefresh] using [observedAt] or a
  ///   parsed [generatedAt] timestamp so fresh disk caches survive app restarts
  ///   and DMG updates without forcing redundant live reloads.
  /// Determines whether an automatic startup/mount background refresh should
  /// run for [serviceId] when valid cached data already exists.
  ///
  /// Strictly honors `specFor(serviceId).autoRefreshOnStartup` in addition to
  /// `softTtl` and failure backoff so low-frequency / startup-disabled cards
  /// render directly from disk cache with zero loading spinner on reopen.
  bool shouldAutoRefreshOnStartup(
    String serviceId, {
    DateTime? observedAt,
  }) {
    if (!specFor(serviceId).autoRefreshOnStartup) {
      return false;
    }
    return shouldAutoRefresh(serviceId, observedAt: observedAt);
  }

  bool shouldRevalidateCached(
    String serviceId, {
    String? status,
    String? generatedAt,
    DateTime? observedAt,
    bool startup = false,
  }) {
    if (isInBackoff(serviceId)) {
      return false;
    }
    if (status != null && status.trim().toLowerCase() != 'ready') {
      return true;
    }
    if (startup && !specFor(serviceId).autoRefreshOnStartup) {
      return false;
    }
    final parsed =
        observedAt ??
        (generatedAt == null ? null : DateTime.tryParse(generatedAt.trim()));
    return shouldAutoRefresh(serviceId, observedAt: parsed);
  }

  /// Returns the staged startup delay for [serviceId] based on its
  /// [StartupSyncTier].
  Duration startupDelayFor(String serviceId) {
    switch (specFor(serviceId).startupTier) {
      case StartupSyncTier.tier1Core:
        return _tier1Delay;
      case StartupSyncTier.tier2HighFreqCard:
        return _tier2Delay;
      case StartupSyncTier.tier3IdlePrewarm:
        return _tier3Delay;
    }
  }
}
