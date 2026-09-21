import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/service_catalog_repository.dart';
import '../overview/overview_data.dart';
import '../overview/overview_page.dart';
import '../services/service_models.dart';

class ThyouAppShell extends StatelessWidget {
  const ThyouAppShell({
    super.key,
    required this.overview,
    required this.onRetry,
    this.accountLabel,
    this.cacheOnly = false,
    this.serviceCatalogRepository,
    this.onLogout,
    this.onRequestLogin,
    this.onServiceAction,
    this.schedulePageBuilder,
    this.coursesPageBuilder,
    this.onNotifications,
    this.onTodos,
  });

  final AsyncValue<OverviewData> overview;
  final VoidCallback onRetry;
  final String? accountLabel;

  /// True when the primary Identity proof is expired.  The shell may still
  /// render Rust-validated cache results, but it must not imply that live
  /// authentication is available.
  final bool cacheOnly;
  final ServiceCatalogRepository? serviceCatalogRepository;
  final VoidCallback? onLogout;
  final VoidCallback? onRequestLogin;
  final void Function(ServiceItem service, ServiceAction action)?
  onServiceAction;

  final WidgetBuilder? schedulePageBuilder;
  final WidgetBuilder? coursesPageBuilder;
  final VoidCallback? onNotifications;
  final VoidCallback? onTodos;

  @override
  Widget build(BuildContext context) {
    return overview.when(
      loading: () => OverviewPage(
        data: const OverviewData.loading(),
        onRetry: onRetry,
        accountLabel: accountLabel,
        cacheOnly: cacheOnly,
        serviceCatalogRepository: serviceCatalogRepository,
        onLogout: onLogout,
        onRequestLogin: onRequestLogin,
        onServiceAction: onServiceAction,
        schedulePageBuilder: schedulePageBuilder,
        coursesPageBuilder: coursesPageBuilder,
        onNotifications: onNotifications,
        onTodos: onTodos,
      ),
      data: (data) => OverviewPage(
        data: data,
        onRetry: onRetry,
        accountLabel: accountLabel,
        cacheOnly: cacheOnly,
        serviceCatalogRepository: serviceCatalogRepository,
        onLogout: onLogout,
        onRequestLogin: onRequestLogin,
        onServiceAction: onServiceAction,
        schedulePageBuilder: schedulePageBuilder,
        coursesPageBuilder: coursesPageBuilder,
        onNotifications: onNotifications,
        onTodos: onTodos,
      ),
      error: (_, _) => OverviewPage(
        // Keep the authenticated shell usable when a downstream handoff
        // failed.  The service catalog can retry Learn/Registrar with the
        // identity session that already succeeded, so replacing the entire
        // shell with a global error page would make that recovery impossible.
        data: const OverviewData(),
        sectionErrors: const OverviewSectionErrors(
          courses: '暂时无法加载概览',
          schedule: '暂时无法加载概览',
          todos: '暂时无法加载概览',
          updates: '暂时无法加载概览',
        ),
        onRetry: onRetry,
        accountLabel: accountLabel,
        cacheOnly: cacheOnly,
        serviceCatalogRepository: serviceCatalogRepository,
        onLogout: onLogout,
        onRequestLogin: onRequestLogin,
        onServiceAction: onServiceAction,
        schedulePageBuilder: schedulePageBuilder,
        coursesPageBuilder: coursesPageBuilder,
        onNotifications: onNotifications,
        onTodos: onTodos,
      ),
    );
  }
}
