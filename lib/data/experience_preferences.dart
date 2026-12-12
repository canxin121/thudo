import 'package:flutter/foundation.dart';

/// Presentation only. Persistence and validation are owned by Rust and scoped
/// to the last verified account, never by a device-wide Flutter preferences key.
@immutable
class DashboardPreferences {
  const DashboardPreferences({
    this.compact = false,
    this.autoRefresh = true,
    this.preload = true,
    this.sectionOrder = const ['schedule', 'todos', 'services'],
    this.hiddenSections = const [],
    this.pinnedServices = const [
      'learn',
      'registrar',
      'electricity',
      'campus_card',
      'info',
      'library',
    ],
  });
  final bool compact;
  final bool autoRefresh;
  final bool preload;
  final List<String> sectionOrder;
  final List<String> hiddenSections;
  final List<String> pinnedServices;

  DashboardPreferences copyWith({
    bool? compact,
    bool? autoRefresh,
    bool? preload,
    List<String>? sectionOrder,
    List<String>? hiddenSections,
    List<String>? pinnedServices,
  }) => DashboardPreferences(
    compact: compact ?? this.compact,
    autoRefresh: autoRefresh ?? this.autoRefresh,
    preload: preload ?? this.preload,
    sectionOrder: List.unmodifiable(sectionOrder ?? this.sectionOrder),
    hiddenSections: List.unmodifiable(hiddenSections ?? this.hiddenSections),
    pinnedServices: List.unmodifiable(pinnedServices ?? this.pinnedServices),
  );
}

abstract interface class ExperienceRuntimeGateway {
  Future<DashboardPreferences> loadExperiencePreferences();
  Future<DashboardPreferences> saveExperiencePreferences(
    DashboardPreferences value,
  );
}

abstract interface class WorkspacePrefetchRuntimeGateway {
  /// One lightweight, read-only target. No full-semester scan, independent
  /// login, payment, reservation, disconnect or verification-code request.
  Future<void> prefetchCourses();
  void cancelQueuedPrefetch();
}

/// Small presentation projection of a validated Rust response. No separate
/// business-data cache is created here; original provenance travels with it.
class ServiceGlanceData {
  const ServiceGlanceData({
    required this.headline,
    required this.detail,
    required this.source,
    required this.status,
    required this.generatedAt,
  });
  final String headline;
  final String detail;
  final String source;
  final String status;
  final String generatedAt;
}

abstract interface class HomepageGlanceRuntimeGateway {
  Future<ServiceGlanceData> loadServiceGlance(String serviceId);
}

abstract interface class SwrGlanceRuntimeGateway
    implements HomepageGlanceRuntimeGateway {
  Future<ServiceGlanceData?> peekServiceGlance(String serviceId);
  Future<ServiceGlanceData> refreshServiceGlance(String serviceId);
}
