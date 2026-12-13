import 'package:material_ui/material_ui.dart';

enum ServiceCategory {
  academics,
  campus,
  connectivity,
  library,
  administration,
  life,
  other,
}

extension ServiceCategoryPresentation on ServiceCategory {
  String get label => switch (this) {
    ServiceCategory.academics => '学习',
    ServiceCategory.campus => '校园',
    ServiceCategory.connectivity => '网络',
    ServiceCategory.library => '图书馆',
    ServiceCategory.administration => '教务',
    ServiceCategory.life => '生活',
    ServiceCategory.other => '其他',
  };

  IconData get icon => switch (this) {
    ServiceCategory.academics => Icons.auto_stories_outlined,
    ServiceCategory.campus => Icons.account_balance_outlined,
    ServiceCategory.connectivity => Icons.wifi_outlined,
    ServiceCategory.library => Icons.local_library_outlined,
    ServiceCategory.administration => Icons.assignment_outlined,
    ServiceCategory.life => Icons.local_cafe_outlined,
    ServiceCategory.other => Icons.widgets_outlined,
  };
}

enum ServiceIcon {
  wifi,
  identity,
  calendar,
  grade,
  library,
  campusCard,
  classroom,
  news,
  laundry,
  generic,
}

extension ServiceIconPresentation on ServiceIcon {
  IconData get data => switch (this) {
    ServiceIcon.wifi => Icons.wifi_outlined,
    ServiceIcon.identity => Icons.verified_user_outlined,
    ServiceIcon.calendar => Icons.calendar_month_outlined,
    ServiceIcon.grade => Icons.school_outlined,
    ServiceIcon.library => Icons.local_library_outlined,
    ServiceIcon.campusCard => Icons.credit_card_outlined,
    ServiceIcon.classroom => Icons.meeting_room_outlined,
    ServiceIcon.news => Icons.newspaper_outlined,
    ServiceIcon.laundry => Icons.local_laundry_service_outlined,
    ServiceIcon.generic => Icons.widgets_outlined,
  };
}

enum ServiceStatus { available, degraded, unavailable, unknown }

extension ServiceStatusPresentation on ServiceStatus {
  String get label => switch (this) {
    ServiceStatus.available => '正常',
    ServiceStatus.degraded => '部分可用',
    ServiceStatus.unavailable => '暂不可用',
    ServiceStatus.unknown => '未知',
  };
}

/// Safe metadata copied from one Rust service-catalog capability.
///
/// The key is the only value used to select a Flutter action. The other
/// fields keep the bridge contract inspectable at the UI boundary so the
/// detail page can describe the access and authentication policy returned by
/// Rust instead of silently applying a different policy.
@immutable
class ServiceCapabilityMetadata {
  const ServiceCapabilityMetadata({
    required this.key,
    this.displayNameKey,
    this.access,
    this.authentication,
  });

  final String key;
  final String? displayNameKey;
  final String? access;
  final String? authentication;

  @override
  int get hashCode =>
      key.hashCode ^
      displayNameKey.hashCode ^
      access.hashCode ^
      authentication.hashCode;

  @override
  bool operator ==(Object other) {
    return identical(this, other) ||
        other is ServiceCapabilityMetadata &&
            key == other.key &&
            displayNameKey == other.displayNameKey &&
            access == other.access &&
            authentication == other.authentication;
  }
}

/// Stable service IDs mirrored from Rust's standard catalog. The Flutter
/// layer uses these only as a rendering safety boundary; the runtime catalog
/// remains the source of which services are present and which capabilities are
/// currently advertised.
const standardCatalogServiceIds = <String>{
  'identity',
  'learn',
  'registrar',
  'info',
  'classroom',
  'electricity',
  'usereg',
  'tunet',
  'library',
  'campus_card',
};

/// Infrastructure is intentionally excluded even if a malformed fixture or
/// a future bridge accidentally marks it visible.
const standardVisibleCatalogServiceIds = <String>{
  'learn',
  'registrar',
  'info',
  'classroom',
  'electricity',
  'usereg',
  'tunet',
  'library',
  'campus_card',
};

@immutable
class ServiceItem {
  const ServiceItem({
    required this.id,
    required this.title,
    required this.category,
    this.summary,
    this.icon = ServiceIcon.generic,
    this.customIcon,
    this.keywords = const [],
    this.status = ServiceStatus.unknown,
    this.statusLabel,
    this.availability = 'unknown',
    this.authenticationSource = 'unknown',
    this.capabilities = const [],
    this.capabilityMetadata = const [],
  });

  final String id;
  final String title;
  final String? summary;
  final ServiceCategory category;
  final ServiceIcon icon;
  final IconData? customIcon;
  final List<String> keywords;
  final ServiceStatus status;
  final String? statusLabel;

  IconData get resolvedIcon => customIcon ?? icon.data;

  bool matchesSearch(String normalizedQuery) {
    if (normalizedQuery.isEmpty) return true;
    if (title.toLowerCase().contains(normalizedQuery)) return true;
    if (category.label.toLowerCase().contains(normalizedQuery)) return true;
    final text = summary;
    if (text != null && text.toLowerCase().contains(normalizedQuery)) {
      return true;
    }
    return keywords.any(
      (keyword) => keyword.toLowerCase().contains(normalizedQuery),
    );
  }

  /// The lossless coarse availability value returned by Rust. Keeping this
  /// alongside the display status prevents detail actions from inferring
  /// authentication state from a localized Chinese label.
  final String availability;

  /// Rust authorizes these read entry points before lazy handoff; this must
  /// not be used as proof that a remote service or independent login succeeded.
  bool get canRead =>
      status == ServiceStatus.available ||
      status == ServiceStatus.degraded ||
      availability == 'load_on_demand';

  /// Coarse authentication boundary supplied by Rust.  It never contains a
  /// credential or a session value.
  final String authenticationSource;

  /// Stable capability keys advertised by the service catalog.
  ///
  /// These are presentation metadata only. They do not contain URLs,
  /// session state, credentials, or live service values.
  final List<String> capabilities;

  /// The lossless safe metadata for [capabilities] when it was supplied by
  /// the generated Rust bridge. Hand-built fixtures may leave this empty; the
  /// detail mapper then uses its checked local fallback for presentation.
  final List<ServiceCapabilityMetadata> capabilityMetadata;

  String get resolvedStatusLabel => statusLabel ?? status.label;
}

enum ServiceActionStyle { primary, secondary, destructive }

@immutable
class ServiceAction {
  const ServiceAction({
    required this.id,
    required this.label,
    this.icon,
    this.style = ServiceActionStyle.secondary,
    this.enabled = true,
  });

  final String id;
  final String label;
  final IconData? icon;
  final ServiceActionStyle style;
  final bool enabled;
}

@immutable
class ServiceDetailEntry {
  const ServiceDetailEntry({required this.label, required this.value});

  final String label;
  final String value;
}

@immutable
class ServiceDetailSection {
  const ServiceDetailSection({required this.title, this.entries = const []});

  final String title;
  final List<ServiceDetailEntry> entries;
}

@immutable
class ServiceDetailData {
  const ServiceDetailData({
    required this.service,
    this.description,
    this.updatedLabel,
    this.facts = const [],
    this.sections = const [],
    this.actions = const [],
  });

  final ServiceItem service;
  final String? description;
  final String? updatedLabel;
  final List<ServiceDetailEntry> facts;
  final List<ServiceDetailSection> sections;
  final List<ServiceAction> actions;
}

sealed class ServiceCatalogState {
  const ServiceCatalogState._();

  const factory ServiceCatalogState.loading() = ServiceCatalogLoadingState;

  factory ServiceCatalogState.ready(Iterable<ServiceItem> services) =>
      ServiceCatalogReadyState(List<ServiceItem>.unmodifiable(services));

  const factory ServiceCatalogState.error(String message) =
      ServiceCatalogErrorState;
}

final class ServiceCatalogLoadingState extends ServiceCatalogState {
  const ServiceCatalogLoadingState() : super._();
}

final class ServiceCatalogReadyState extends ServiceCatalogState {
  const ServiceCatalogReadyState(this.services) : super._();

  final List<ServiceItem> services;
}

final class ServiceCatalogErrorState extends ServiceCatalogState {
  const ServiceCatalogErrorState(this.message) : super._();

  final String message;
}

sealed class ServiceDetailState {
  const ServiceDetailState._();

  const factory ServiceDetailState.loading() = ServiceDetailLoadingState;

  const factory ServiceDetailState.ready(ServiceDetailData data) =
      ServiceDetailReadyState;

  const factory ServiceDetailState.error(String message) =
      ServiceDetailErrorState;
}

final class ServiceDetailLoadingState extends ServiceDetailState {
  const ServiceDetailLoadingState() : super._();
}

final class ServiceDetailReadyState extends ServiceDetailState {
  const ServiceDetailReadyState(this.data) : super._();

  final ServiceDetailData data;
}

final class ServiceDetailErrorState extends ServiceDetailState {
  const ServiceDetailErrorState(this.message) : super._();

  final String message;
}
