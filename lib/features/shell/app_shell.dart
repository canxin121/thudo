import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/service_catalog_repository.dart';
import '../../data/experience_preferences.dart';
import '../../data/residence_preferences.dart';
import '../../state/campus_auth_controller.dart' show runtimeErrorMessage;
import '../overview/overview_data.dart';
import '../overview/overview_page.dart';
import '../services/service_models.dart';

class ThudoAppShell extends StatelessWidget {
  const ThudoAppShell({
    super.key,
    required this.overview,
    required this.onRetry,
    this.onRefreshOverview,
    this.onPullToRefresh,
    this.accountLabel,
    this.accountManagement,
    this.cacheOnly = false,
    this.recoveryNotice,
    this.serviceCatalogRepository,
    this.onLogout,
    this.onRequestLogin,
    this.onServiceAction,
    this.schedulePageBuilder,
    this.coursesPageBuilder,
    this.onCourseTap,
    this.onNotifications,
    this.onTodos,
    this.todosSection,
    this.preferences = const DashboardPreferences(),
    this.preferencesReady = true,
    this.preferencesError,
    this.onSavePreferences,
    this.residencePreferences = const ResidencePreferences(),
    this.residencePreferencesReady = true,
    this.residencePreferencesError,
    this.onAutomaticRefresh,
    this.onPrefetch,
    this.onCancelPrefetch,
    this.onLoadServiceGlance,
    this.onPeekServiceGlance,
    this.onRefreshServiceGlance,
    this.onOpenLaundry,
    this.peerServices = const [],
    this.onPeerServiceTap,
  });

  final AsyncValue<OverviewData> overview;
  final VoidCallback onRetry;

  /// Re-reads only the Rust overview snapshot, for the per-card refresh
  /// buttons.  Defaults to [onRetry] when the host does not provide it.
  final VoidCallback? onRefreshOverview;
  final Future<void> Function()? onPullToRefresh;
  final String? accountLabel;
  final Widget? accountManagement;

  /// True when the primary Identity proof is expired.  The shell may still
  /// render Rust-validated cache results, but it must not imply that live
  /// authentication is available.
  final bool cacheOnly;
  final Widget? recoveryNotice;
  final ServiceCatalogRepository? serviceCatalogRepository;
  final VoidCallback? onLogout;
  final VoidCallback? onRequestLogin;
  final void Function(ServiceItem service, ServiceAction action)?
  onServiceAction;

  final WidgetBuilder? schedulePageBuilder;
  final WidgetBuilder? coursesPageBuilder;
  final ValueChanged<Course>? onCourseTap;
  final VoidCallback? onNotifications;
  final VoidCallback? onTodos;
  final Widget? todosSection;

  final DashboardPreferences preferences;
  final bool preferencesReady;
  final String? preferencesError;
  final Future<void> Function(DashboardPreferences)? onSavePreferences;
  final ResidencePreferences residencePreferences;
  final bool residencePreferencesReady;
  final String? residencePreferencesError;
  final VoidCallback? onAutomaticRefresh;
  final Future<void> Function()? onPrefetch;
  final VoidCallback? onCancelPrefetch;
  final Future<ServiceGlanceData> Function(String)? onLoadServiceGlance;
  final Future<ServiceGlanceData?> Function(String)? onPeekServiceGlance;
  final Future<ServiceGlanceData> Function(String)? onRefreshServiceGlance;
  final VoidCallback? onOpenLaundry;
  final List<ServiceItem> peerServices;
  final ValueChanged<ServiceItem>? onPeerServiceTap;

  @override
  Widget build(BuildContext context) {
    // Provider invalidation may retain a previous AsyncValue internally.
    // Never project it into a newly mounted account shell. In-place refreshes
    // use OverviewData.isRefreshing and therefore keep their safe current data.
    final data = overview.isLoading
        ? const OverviewData.loading()
        : overview.hasError
        ? const OverviewData()
        : overview.requireValue;
    final errorMessage = overview.hasError
        ? runtimeErrorMessage(overview.error!)
        : null;
    return OverviewPage(
      data: data,
      sectionErrors: errorMessage != null
          ? OverviewSectionErrors(
              courses: errorMessage,
              schedule: errorMessage,
              todos: errorMessage,
              updates: errorMessage,
            )
          : null,
      onRetry: onRetry,
      onRefreshOverview: onRefreshOverview,
      onPullToRefresh: onPullToRefresh,
      accountLabel: accountLabel,
      accountManagement: accountManagement,
      cacheOnly: cacheOnly,
      recoveryNotice: recoveryNotice,
      serviceCatalogRepository: serviceCatalogRepository,
      onLogout: onLogout,
      onRequestLogin: onRequestLogin,
      onServiceAction: onServiceAction,
      schedulePageBuilder: schedulePageBuilder,
      coursesPageBuilder: coursesPageBuilder,
      onCourseTap: onCourseTap,
      onNotifications: onNotifications,
      onTodos: onTodos,
      todosSection: todosSection,
      preferences: preferences,
      preferencesReady: preferencesReady,
      preferencesError: preferencesError,
      onSavePreferences: onSavePreferences,
      residencePreferences: residencePreferences,
      residencePreferencesReady: residencePreferencesReady,
      residencePreferencesError: residencePreferencesError,
      onAutomaticRefresh: onAutomaticRefresh,
      onPrefetch: onPrefetch,
      onCancelPrefetch: onCancelPrefetch,
      onLoadServiceGlance: onLoadServiceGlance,
      onPeekServiceGlance: onPeekServiceGlance,
      onRefreshServiceGlance: onRefreshServiceGlance,
      onOpenLaundry: onOpenLaundry,
      peerServices: peerServices,
      onPeerServiceTap: onPeerServiceTap,
    );
  }
}
