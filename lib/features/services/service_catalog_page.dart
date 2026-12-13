import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:forui/forui.dart';

import 'package:thudo/core/core.dart';
import 'package:thudo/data/service_catalog_repository.dart';

import '../info_portal/info_department_page.dart';
import '../info_portal/info_events_page.dart';
import '../info_portal/info_news_page.dart';
import '../info_portal/info_portal_directory_page.dart';
import '../info_portal/info_service_hall_page.dart';
import '../info_portal/info_workbench_page.dart';
import '../public_campus/campus_webview_hub_page.dart';
import '../public_campus/ecollection_page.dart';
import '../public_campus/hospital_medicine_page.dart';
import '../public_campus/phonebook_page.dart';
import 'extra_campus_services_page.dart';
import 'peer_service_registry.dart';
import 'service_models.dart';
import 'widgets/service_card.dart';
import 'widgets/service_category_filter.dart';
import 'widgets/service_state_views.dart';

class ServiceCatalogPage extends StatefulWidget {
  const ServiceCatalogPage({
    super.key,
    this.state = const ServiceCatalogState.error('服务目录未配置，无法确认可用能力'),
    this.repository,
    this.peerServices = const [],
    this.onPeerServiceTap,
    this.title = '校园服务',
    this.subtitle,
    this.initialCategory,
    this.availableCategories,
    this.onBack,
    this.onRetry,
    this.onCategoryChanged,
    this.onServiceTap,
    this.previewBuilder,
    this.onOpenLaundry,
    this.emptyTitle = '暂无服务',
    this.emptyMessage = '服务会显示在这里',
    this.filteredEmptyTitle = '没有匹配服务',
    this.filteredEmptyMessage = '换个分类试试',
    this.showPortalServices = true,
    this.onPortalServiceTap,
  });

  final ServiceCatalogState state;
  final ServiceCatalogRepository? repository;
  final List<ServiceItem> peerServices;
  final ValueChanged<ServiceItem>? onPeerServiceTap;
  final String title;
  final String? subtitle;
  final ServiceCategory? initialCategory;
  final List<ServiceCategory>? availableCategories;
  final VoidCallback? onBack;
  final VoidCallback? onRetry;
  final ValueChanged<ServiceCategory?>? onCategoryChanged;
  final ValueChanged<ServiceItem>? onServiceTap;
  final Widget? Function(BuildContext, ServiceItem)? previewBuilder;
  final VoidCallback? onOpenLaundry;
  final String emptyTitle;
  final String emptyMessage;
  final String filteredEmptyTitle;
  final String filteredEmptyMessage;
  final bool showPortalServices;
  final ValueChanged<InfoPortalServiceSpec>? onPortalServiceTap;

  @override
  State<ServiceCatalogPage> createState() => _ServiceCatalogPageState();
}

class _ServiceCatalogPageState extends State<ServiceCatalogPage> {
  final List<String> _recentServiceIds = <String>[];

  late ServiceCategory? _selectedCategory = widget.initialCategory;
  final TextEditingController _searchController = TextEditingController();
  String _searchQuery = '';
  late ServiceCatalogState _repositoryState = widget.state;
  var _loadGeneration = 0;

  void _recordRecentService(String serviceId) {
    _recentServiceIds.remove(serviceId);
    _recentServiceIds.insert(0, serviceId);
    if (_recentServiceIds.length > 6) {
      _recentServiceIds.removeRange(6, _recentServiceIds.length);
    }
    if (mounted) {
      setState(() {});
    }
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  @override
  void initState() {
    super.initState();
    if (widget.repository != null) {
      _repositoryState = const ServiceCatalogState.loading();
      unawaited(_loadRepository());
    }
  }

  @override
  void didUpdateWidget(covariant ServiceCatalogPage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.initialCategory != widget.initialCategory) {
      _selectedCategory = widget.initialCategory;
    }
    if (oldWidget.repository != widget.repository) {
      _loadGeneration++;
      _repositoryState = widget.state;
      if (widget.repository != null) {
        unawaited(_loadRepository());
      }
    } else if (widget.repository == null) {
      _repositoryState = widget.state;
    }
  }

  ({List<ServiceItem> services, Set<String> peerIds}) _mergeServices(
    ServiceCatalogState backendState,
  ) {
    final coreServices = backendState is ServiceCatalogReadyState
        ? backendState.services
        : const <ServiceItem>[];
    final merged = <ServiceItem>[];
    final seenIds = <String>{};
    final peerIds = <String>{};

    for (final service in coreServices) {
      if (seenIds.add(service.id)) {
        merged.add(service);
      }
    }
    for (final service in widget.peerServices) {
      if (seenIds.add(service.id)) {
        merged.add(service);
        peerIds.add(service.id);
      }
    }
    if (widget.onOpenLaundry != null && seenIds.add(laundryServiceItem.id)) {
      merged.add(laundryServiceItem);
      peerIds.add(laundryServiceItem.id);
    }

    return (services: merged, peerIds: peerIds);
  }

  VoidCallback? _tapHandlerFor(ServiceItem service, Set<String> peerIds) {
    VoidCallback? baseHandler;
    if (service.id == 'laundry') {
      if (widget.onOpenLaundry != null) {
        baseHandler = widget.onOpenLaundry;
      } else if (widget.onPeerServiceTap != null) {
        baseHandler = () => widget.onPeerServiceTap!(service);
      }
    } else if (peerIds.contains(service.id)) {
      if (widget.onPeerServiceTap != null) {
        baseHandler = () => widget.onPeerServiceTap!(service);
      } else {
        baseHandler = () => openPeerService(
          context,
          service.id,
          onOpenLaundry: widget.onOpenLaundry,
        );
      }
    } else if (widget.onServiceTap != null) {
      baseHandler = () => widget.onServiceTap!(service);
    }
    if (baseHandler == null) return null;
    final handler = baseHandler;
    return () {
      _recordRecentService(service.id);
      handler();
    };
  }

  @override
  Widget build(BuildContext context) {
    final backendState = _state;
    final (:services, :peerIds) = _mergeServices(backendState);
    final query = _searchQuery.trim().toLowerCase();
    final categories = _categoriesFor(services);
    final selectedCategory = categories.contains(_selectedCategory)
        ? _selectedCategory
        : null;
    final filteredServices = services
        .where((service) {
          if (selectedCategory != null &&
              service.category != selectedCategory) {
            return false;
          }
          return service.matchesSearch(query);
        })
        .toList(growable: false);
    final allowedPortalGroups = _portalGroupsForCategory(selectedCategory);
    final hasMatchingPortalServices =
        widget.showPortalServices &&
        allInfoPortalServices.any(
          (spec) =>
              (allowedPortalGroups == null ||
                  allowedPortalGroups.contains(spec.group)) &&
              spec.matchesQuery(query),
        );
    final matchingEnhancedEntries = widget.showPortalServices
        ? _infoPortalEnhancedEntries
              .where(
                (entry) =>
                    (selectedCategory == null ||
                        entry.categories.contains(selectedCategory)) &&
                    entry.matchesQuery(query),
              )
              .toList(growable: false)
        : const <_InfoPortalEnhancedEntry>[];
    final hasMatchingEnhancedPortal = matchingEnhancedEntries.isNotEmpty;
    final matchingPublicCampusEntries = widget.showPortalServices
        ? _publicCampusEntries
              .where(
                (entry) =>
                    (selectedCategory == null ||
                        entry.categories.contains(selectedCategory)) &&
                    entry.matchesQuery(query),
              )
              .toList(growable: false)
        : const <_InfoPortalEnhancedEntry>[];
    final hasMatchingPublicCampus = matchingPublicCampusEntries.isNotEmpty;

    final serviceById = <String, ServiceItem>{
      for (final service in services) service.id: service,
    };
    final recentServices = <ServiceItem>[
      for (final id in _recentServiceIds) ?serviceById[id],
    ];
    final glanceEntries = <({ServiceItem service, Widget preview})>[];
    final staticServices = <ServiceItem>[];
    for (final service in filteredServices) {
      final preview = widget.previewBuilder?.call(context, service);
      if (preview != null) {
        glanceEntries.add((service: service, preview: preview));
      } else {
        staticServices.add(service);
      }
    }

    return thudoEnsureForuiTheme(
      context,
      FScaffold(
        childPad: false,
        child: Material(
          type: MaterialType.transparency,
          child: SafeArea(
            child: SingleChildScrollView(
              child: ThudoContent(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    _CatalogHeader(
                      title: widget.title,
                      subtitle: widget.subtitle,
                      onBack: widget.onBack,
                    ),
                    const SizedBox(height: ThudoSpacing.md),
                    ThudoTextField(
                      controller: _searchController,
                      onChanged: (value) => setState(() => _searchQuery = value),
                      textInputAction: TextInputAction.search,
                      hint: '搜索校园服务、信息门户、选课、成绩单、访客报备、邮箱…',
                      prefixIcon: const Icon(Icons.search_rounded, size: 20),
                      suffixIcon: _searchQuery.isEmpty
                          ? null
                          : ThudoIconButton(
                              tooltip: '清空搜索',
                              icon: const Icon(Icons.close_rounded, size: 18),
                              onPressed: () {
                                _searchController.clear();
                                setState(() => _searchQuery = '');
                              },
                            ),
                    ),
                    if (query.isEmpty &&
                        selectedCategory == null &&
                        recentServices.isNotEmpty) ...[
                      const SizedBox(height: ThudoSpacing.sm),
                      _RecentlyUsedStrip(
                        services: recentServices,
                        tapHandlerFor: (service) =>
                            _tapHandlerFor(service, peerIds),
                      ),
                    ],
                    if (categories.isNotEmpty) ...[
                      const SizedBox(height: ThudoSpacing.sm),
                      ServiceCategoryFilter(
                        categories: categories,
                        selectedCategory: selectedCategory,
                        onChanged: _selectCategory,
                      ),
                    ],
                    const SizedBox(height: ThudoSpacing.md),
                    if (services.isEmpty)
                      _EmptyCatalogStateView(
                        state: backendState,
                        onRetry: _retryCallback,
                      )
                    else ...[
                      if (backendState is ServiceCatalogLoadingState) ...[
                        const _CatalogStatusNotice.loading(
                          message: '正在同步核心校园服务…',
                        ),
                        const SizedBox(height: ThudoSpacing.sm),
                      ] else if (backendState case ServiceCatalogErrorState(
                        :final message,
                      )) ...[
                        _CatalogStatusNotice.error(
                          message: message.trim().isEmpty
                              ? '部分核心校园服务暂时不可用'
                              : message,
                          onRetry: _retryCallback,
                        ),
                        const SizedBox(height: ThudoSpacing.sm),
                      ],
                      if (filteredServices.isEmpty &&
                          !hasMatchingPortalServices &&
                          !hasMatchingEnhancedPortal &&
                          !hasMatchingPublicCampus)
                        _StateSurface(
                          child: ServiceEmptyState(
                            title: widget.filteredEmptyTitle,
                            message: query.isNotEmpty
                                ? '换个关键词或分类试试'
                                : widget.filteredEmptyMessage,
                          ),
                        )
                      else ...[
                        if (glanceEntries.isNotEmpty) ...[
                          _CatalogSectionHeader(
                            icon: Icons.bolt_rounded,
                            title: '实时概况',
                            count: glanceEntries.length,
                          ),
                          const SizedBox(height: ThudoSpacing.sm),
                          _LiveGlanceGrid(
                            entries: glanceEntries,
                            tapHandlerFor: (service) =>
                                _tapHandlerFor(service, peerIds),
                          ),
                        ],
                        if (staticServices.isNotEmpty ||
                            (widget.showPortalServices &&
                                hasMatchingEnhancedPortal)) ...[
                          if (glanceEntries.isNotEmpty)
                            const SizedBox(height: ThudoSpacing.lg),
                          _CompactNativeBentoSection(
                            key: const ValueKey<String>(
                              'info-portal-enhanced-section',
                            ),
                            services: staticServices,
                            enhancedEntries: widget.showPortalServices
                                ? matchingEnhancedEntries
                                : const [],
                            tapHandlerFor: (service) =>
                                _tapHandlerFor(service, peerIds),
                            groupByCategory:
                                selectedCategory == null && query.isEmpty,
                          ),
                        ],
                      ],
                    ],
                    if (widget.showPortalServices &&
                        hasMatchingPublicCampus) ...[
                      const SizedBox(height: ThudoSpacing.lg),
                      _InfoPortalEnhancedSection(
                        key: const ValueKey<String>(
                          'public-campus-services-section',
                        ),
                        title: '公共校园服务',
                        subtitle:
                            '93001 校内电话查号、校医院药品查询、图书馆电子资源与高危业务 WebView 直达',
                        badgeLabel: '直达',
                        headerIcon: Icons.public_outlined,
                        entryKeyPrefix: 'public-campus-',
                        entries: matchingPublicCampusEntries,
                      ),
                    ],
                    if (widget.showPortalServices &&
                        hasMatchingPortalServices) ...[
                      const SizedBox(height: ThudoSpacing.lg),
                      _LinkedInfoPortalSection(
                        key: const ValueKey<String>(
                          'info-portal-services-section',
                        ),
                        searchQuery: _searchQuery,
                        allowedGroups: allowedPortalGroups,
                        onOpen: widget.onPortalServiceTap,
                      ),
                    ],
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  ServiceCatalogState get _state =>
      widget.repository == null ? widget.state : _repositoryState;

  VoidCallback? get _retryCallback {
    if (widget.repository == null && widget.onRetry == null) {
      return null;
    }
    return _retry;
  }

  Future<void> _loadRepository() async {
    final repository = widget.repository;
    if (repository == null) {
      return;
    }

    final generation = ++_loadGeneration;
    if (mounted) {
      setState(() => _repositoryState = const ServiceCatalogState.loading());
    }

    try {
      final services = await repository.load();
      if (!mounted || generation != _loadGeneration) {
        return;
      }
      setState(() => _repositoryState = ServiceCatalogState.ready(services));
    } on Object catch (error) {
      if (!mounted || generation != _loadGeneration) {
        return;
      }
      setState(
        () => _repositoryState = ServiceCatalogState.error(
          serviceCatalogErrorMessage(error),
        ),
      );
    }
  }

  void _retry() {
    widget.onRetry?.call();
    if (widget.repository != null) {
      unawaited(_loadRepository());
    }
  }

  void _selectCategory(ServiceCategory? category) {
    if (_selectedCategory == category) {
      return;
    }
    setState(() => _selectedCategory = category);
    widget.onCategoryChanged?.call(category);
  }

  List<ServiceCategory> _categoriesFor(List<ServiceItem> services) {
    final supplied = widget.availableCategories;
    if (supplied != null) {
      return _uniqueCategories(supplied);
    }
    if (services.isEmpty) {
      return const [];
    }

    final present = services.map((service) => service.category).toSet();
    return [
      for (final category in ServiceCategory.values)
        if (present.contains(category)) category,
    ];
  }

  List<ServiceCategory> _uniqueCategories(Iterable<ServiceCategory> values) {
    final seen = <ServiceCategory>{};
    return [
      for (final value in values)
        if (seen.add(value)) value,
    ];
  }
}

String serviceCatalogErrorMessage(Object error) {
  if (error case ServiceCatalogRepositoryException(:final userMessage)) {
    return userMessage;
  }
  return '服务暂时无法显示';
}

class _CatalogHeader extends StatelessWidget {
  const _CatalogHeader({
    required this.title,
    required this.subtitle,
    required this.onBack,
  });

  final String title;
  final String? subtitle;
  final VoidCallback? onBack;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (onBack != null) ...[
          ThudoButton.icon(
            variant: FButtonVariant.ghost,
            size: FButtonSizeVariant.sm,
            semanticsLabel: '返回',
            onPress: onBack,
            child: const Icon(Icons.arrow_back),
          ),
          const SizedBox(width: ThudoSpacing.md),
        ],
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(title, style: theme.textTheme.headlineMedium),
              if (subtitle case final text? when text.trim().isNotEmpty) ...[
                const SizedBox(height: ThudoSpacing.xs),
                Text(
                  text,
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
              ],
            ],
          ),
        ),
      ],
    );
  }
}

class _EmptyCatalogStateView extends StatelessWidget {
  const _EmptyCatalogStateView({required this.state, required this.onRetry});

  final ServiceCatalogState state;
  final VoidCallback? onRetry;

  @override
  Widget build(BuildContext context) {
    if (state is ServiceCatalogLoadingState) {
      return const ServiceLoadingView();
    }
    if (state case ServiceCatalogErrorState(:final message)) {
      return _StateSurface(
        child: ServiceErrorState(
          message: message.trim().isEmpty ? '请稍后再试' : message,
          onRetry: onRetry,
        ),
      );
    }
    return _StateSurface(
      child: ServiceErrorState(
        title: '服务目录未确认',
        message: '暂时无法确认可用服务，请刷新后重试',
        onRetry: onRetry,
      ),
    );
  }
}

class _CatalogStatusNotice extends StatelessWidget {
  const _CatalogStatusNotice.loading({required this.message})
    : _isLoading = true,
      onRetry = null;

  const _CatalogStatusNotice.error({required this.message, this.onRetry})
    : _isLoading = false;

  final String message;
  final bool _isLoading;
  final VoidCallback? onRetry;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return ThudoSurface(
      tone: ThudoSurfaceTone.subtle,
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      child: Row(
        children: [
          if (_isLoading)
            const ThudoActivityIndicator(size: 15, label: '正在加载')
          else
            Icon(Icons.info_outline_rounded, size: 18, color: scheme.error),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              message,
              style: theme.textTheme.bodySmall?.copyWith(
                color: _isLoading ? scheme.onSurfaceVariant : scheme.error,
              ),
            ),
          ),
          if (onRetry != null)
            MouseRegion(
              cursor: SystemMouseCursors.click,
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: onRetry,
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 6,
                  ),
                  child: Text(
                    '重试',
                    style: theme.textTheme.labelMedium?.copyWith(
                      color: hasForuiTheme(context)
                          ? FTheme.of(context).colors.primary
                          : scheme.primary,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _RecentlyUsedStrip extends StatelessWidget {
  const _RecentlyUsedStrip({
    required this.services,
    required this.tapHandlerFor,
  });

  final List<ServiceItem> services;
  final VoidCallback? Function(ServiceItem) tapHandlerFor;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return Row(
      children: [
        Icon(
          Icons.history_rounded,
          size: 14,
          color: scheme.onSurfaceVariant,
        ),
        const SizedBox(width: 4),
        Text(
          '最近使用',
          style: theme.textTheme.labelSmall?.copyWith(
            color: scheme.onSurfaceVariant,
            fontWeight: FontWeight.w600,
          ),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: [
                for (var i = 0; i < services.length; i++) ...[
                  if (i > 0) const SizedBox(width: 6),
                  ThudoStatusPill(
                    icon: services[i].resolvedIcon,
                    label: serviceCardDisplayTitle(services[i]),
                    customColor: _domainAccentForService(context, services[i]),
                    variant: ThudoPillVariant.tonal,
                    compact: true,
                    onTap: tapHandlerFor(services[i]),
                  ),
                ],
              ],
            ),
          ),
        ),
      ],
    );
  }
}

class _CatalogSectionHeader extends StatelessWidget {
  const _CatalogSectionHeader({
    required this.icon,
    required this.title,
    this.count,
    this.badgeLabel,
  });

  final IconData icon;
  final String title;
  final int? count;
  final String? badgeLabel;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    return Row(
      children: [
        Icon(icon, size: 18, color: colors.primary),
        const SizedBox(width: ThudoSpacing.xs),
        Text(
          title,
          style: theme.textTheme.titleMedium?.copyWith(
            fontWeight: FontWeight.w600,
          ),
        ),
        if (count != null) ...[
          const SizedBox(width: ThudoSpacing.xs),
          ThudoStatusPill(
            label: '$count',
            tone: ThudoStatusTone.neutral,
            compact: true,
          ),
        ],
        if (badgeLabel != null) ...[
          const SizedBox(width: ThudoSpacing.xs),
          ThudoStatusPill(
            label: badgeLabel!,
            tone: ThudoStatusTone.primary,
            compact: true,
          ),
        ],
      ],
    );
  }
}

class _LiveGlanceGrid extends StatelessWidget {
  const _LiveGlanceGrid({
    required this.entries,
    required this.tapHandlerFor,
  });

  final List<({ServiceItem service, Widget preview})> entries;
  final VoidCallback? Function(ServiceItem) tapHandlerFor;

  @override
  Widget build(BuildContext context) {
    return ThudoCardGrid(
      gap: serviceCardGridGap,
      equalHeights: true,
      perRowHeights: true,
      children: [
        for (final entry in entries)
          ServiceCard(
            key: ValueKey(entry.service.id),
            service: entry.service,
            preview: entry.preview,
            onTap: tapHandlerFor(entry.service),
          ),
      ],
    );
  }
}

class _CompactNativeBentoSection extends StatelessWidget {
  const _CompactNativeBentoSection({
    super.key,
    required this.services,
    required this.enhancedEntries,
    required this.tapHandlerFor,
    required this.groupByCategory,
  });

  final List<ServiceItem> services;
  final List<_InfoPortalEnhancedEntry> enhancedEntries;
  final VoidCallback? Function(ServiceItem) tapHandlerFor;
  final bool groupByCategory;

  @override
  Widget build(BuildContext context) {
    final totalCount = services.length + enhancedEntries.length;
    if (totalCount == 0) return const SizedBox.shrink();

    final theme = Theme.of(context);
    final scheme = theme.colorScheme;

    Widget buildTileForService(ServiceItem service) {
      return ServiceCard(
        key: ValueKey(service.id),
        service: service,
        dense: true,
        onTap: tapHandlerFor(service),
      );
    }

    Widget buildTileForEnhanced(_InfoPortalEnhancedEntry entry) {
      final accent = _domainAccentForEntry(context, entry);
      return _CompactNativeBentoTile(
        key: ValueKey<String>('info-portal-enhanced-${entry.id}'),
        icon: entry.icon,
        accent: accent,
        title: entry.title,
        subtitle: entry.subtitle,
        badgeLabel: '原生',
        onTap: () => Navigator.of(context).push(
          MaterialPageRoute<void>(builder: entry.pageBuilder),
        ),
      );
    }

    final groupedBlocks = <Widget>[];
    if (groupByCategory && services.length >= 6) {
      final byCategory = <ServiceCategory, List<Widget>>{};
      for (final service in services) {
        byCategory
            .putIfAbsent(service.category, () => <Widget>[])
            .add(buildTileForService(service));
      }
      for (final entry in enhancedEntries) {
        final cat = entry.categories.isNotEmpty
            ? entry.categories.first
            : ServiceCategory.campus;
        byCategory
            .putIfAbsent(cat, () => <Widget>[])
            .add(buildTileForEnhanced(entry));
      }
      for (final category in ServiceCategory.values) {
        final tiles = byCategory[category];
        if (tiles == null || tiles.isEmpty) continue;
        final categoryAccent = _domainAccentForCategory(context, category);
        if (groupedBlocks.isNotEmpty) {
          groupedBlocks.add(const SizedBox(height: ThudoSpacing.sm));
        }
        groupedBlocks.add(
          Padding(
            padding: const EdgeInsets.only(bottom: 6),
            child: Row(
              children: [
                Container(
                  width: 7,
                  height: 7,
                  decoration: BoxDecoration(
                    color: categoryAccent,
                    shape: BoxShape.circle,
                  ),
                ),
                const SizedBox(width: 6),
                Text(
                  category.label,
                  style: theme.textTheme.labelMedium?.copyWith(
                    color: scheme.onSurfaceVariant,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(width: 6),
                ThudoStatusPill(
                  label: '${tiles.length}',
                  customColor: categoryAccent,
                  variant: ThudoPillVariant.tonal,
                  compact: true,
                ),
              ],
            ),
          ),
        );
        groupedBlocks.add(
          ThudoCardGrid(
            minCardWidth: 230,
            gap: ThudoSpacing.sm,
            equalHeights: true,
            perRowHeights: true,
            children: tiles,
          ),
        );
      }
    } else {
      groupedBlocks.add(
        ThudoCardGrid(
          minCardWidth: 230,
          gap: ThudoSpacing.sm,
          equalHeights: true,
          perRowHeights: true,
          children: [
            for (final service in services) buildTileForService(service),
            for (final entry in enhancedEntries) buildTileForEnhanced(entry),
          ],
        ),
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        _CatalogSectionHeader(
          icon: Icons.grid_view_rounded,
          title: '更多原生服务',
          count: totalCount,
          badgeLabel: '原生',
        ),
        const SizedBox(height: ThudoSpacing.sm),
        ...groupedBlocks,
      ],
    );
  }
}

class _CompactNativeBentoTile extends StatelessWidget {
  const _CompactNativeBentoTile({
    super.key,
    required this.icon,
    required this.accent,
    required this.title,
    required this.subtitle,
    this.badgeLabel,
    this.onTap,
  });

  final IconData icon;
  final Color accent;
  final String title;
  final String subtitle;
  final String? badgeLabel;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    return Semantics(
      container: true,
      button: onTap != null,
      label: title,
      child: ThudoSurface(
        onTap: onTap,
        padding: const EdgeInsets.symmetric(
          horizontal: ThudoSpacing.md,
          vertical: ThudoSpacing.sm,
        ),
        borderRadius: ThudoRadius.medium,
        child: Row(
          children: [
            _DomainIconBadge(
              icon: icon,
              accent: accent,
              size: 36,
              iconSize: 18,
            ),
            const SizedBox(width: ThudoSpacing.sm),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Row(
                    children: [
                      Flexible(
                        child: Text(
                          title,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.titleSmall?.copyWith(
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                      if (badgeLabel != null) ...[
                        const SizedBox(width: 6),
                        ThudoStatusPill(
                          label: badgeLabel!,
                          customColor: accent,
                          variant: ThudoPillVariant.tonal,
                          compact: true,
                        ),
                      ],
                    ],
                  ),
                  const SizedBox(height: 2),
                  Text(
                    subtitle,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: colors.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: ThudoSpacing.xs),
            Icon(
              Icons.chevron_right_rounded,
              size: 16,
              color: colors.onSurfaceVariant.withValues(alpha: 0.65),
            ),
          ],
        ),
      ),
    );
  }
}

class _StateSurface extends StatelessWidget {
  const _StateSurface({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    return ThudoSurface(padding: EdgeInsets.zero, child: child);
  }
}

Set<InfoPortalGroup>? _portalGroupsForCategory(ServiceCategory? category) {
  if (category == null) return null;
  return switch (category) {
    ServiceCategory.academics => const {InfoPortalGroup.academics},
    ServiceCategory.administration => const {InfoPortalGroup.finance},
    ServiceCategory.life => const {InfoPortalGroup.campusLife},
    ServiceCategory.campus => const {
      InfoPortalGroup.campusLife,
      InfoPortalGroup.digitalAndResearch,
    },
    ServiceCategory.connectivity => const {InfoPortalGroup.digitalAndResearch},
    ServiceCategory.library || ServiceCategory.other => const {},
  };
}

/// Info Portal web shortcuts that also have a dedicated native page in Thudo.
const Set<String> _nativeDuplicatedPortalIds = <String>{
  'campus_mailbox',
  'campus_cloud_drive',
  'rain_classroom',
  'grad_course_selection',
  'undergrad_course_selection',
  'campus_events',
};

class _InfoPortalEnhancedEntry {
  const _InfoPortalEnhancedEntry({
    required this.id,
    required this.title,
    required this.subtitle,
    required this.icon,
    required this.categories,
    required this.keywords,
    required this.pageBuilder,
  });

  final String id;
  final String title;
  final String subtitle;
  final IconData icon;
  final Set<ServiceCategory> categories;
  final List<String> keywords;
  final WidgetBuilder pageBuilder;

  bool matchesQuery(String normalizedQuery) {
    if (normalizedQuery.isEmpty) return true;
    if (title.toLowerCase().contains(normalizedQuery)) return true;
    if (subtitle.toLowerCase().contains(normalizedQuery)) return true;
    return keywords.any(
      (keyword) => keyword.toLowerCase().contains(normalizedQuery),
    );
  }
}

final List<_InfoPortalEnhancedEntry> _infoPortalEnhancedEntries = [
  _InfoPortalEnhancedEntry(
    id: 'workbench',
    title: '工作台与消息',
    subtitle: '信息门户工作台、跨系统待办与站内消息',
    icon: Icons.dashboard_customize_outlined,
    categories: const {ServiceCategory.administration, ServiceCategory.campus},
    keywords: const ['工作台', '消息', '站内消息', '待办', '倒计时', '信息门户', 'workbench'],
    pageBuilder: (_) => const InfoWorkbenchPage(),
  ),
  _InfoPortalEnhancedEntry(
    id: 'events',
    title: '活动日程',
    subtitle: '校园活动日程（原生）、讲座与答辩收藏',
    icon: Icons.event_note_outlined,
    categories: const {ServiceCategory.campus, ServiceCategory.academics},
    keywords: const ['活动', '日程', '校园活动', '讲座', '答辩', '收藏', 'events', 'hdrc'],
    pageBuilder: (_) => const InfoEventsPage(),
  ),
  _InfoPortalEnhancedEntry(
    id: 'directory',
    title: '应用导航与通讯录',
    subtitle: '全量 308 项应用导航与院系服务电话查询',
    icon: Icons.apps_outage_outlined,
    categories: const {
      ServiceCategory.campus,
      ServiceCategory.administration,
      ServiceCategory.connectivity,
    },
    keywords: const [
      '应用导航',
      '应用目录',
      '通讯录',
      '电话',
      '黄页',
      '院系',
      '308',
      'directory',
      'phone',
    ],
    pageBuilder: (_) => const InfoPortalDirectoryPage(),
  ),
  _InfoPortalEnhancedEntry(
    id: 'service-hall',
    title: '师生综合服务大厅',
    subtitle: '538+ 校内办事事项与指南',
    icon: Icons.account_balance_outlined,
    categories: const {
      ServiceCategory.administration,
      ServiceCategory.campus,
      ServiceCategory.academics,
    },
    keywords: const [
      '师生综合服务大厅',
      '服务大厅',
      '办事',
      '办事指南',
      '事项',
      '线上办理',
      '538',
      'service hall',
    ],
    pageBuilder: (_) => const InfoServiceHallPage(),
  ),
  _InfoPortalEnhancedEntry(
    id: 'info-news',
    title: '校内通知与新闻',
    subtitle: '信息门户通知公告、收藏与订阅管理',
    icon: Icons.newspaper_outlined,
    categories: const {
      ServiceCategory.campus,
      ServiceCategory.academics,
      ServiceCategory.administration,
    },
    keywords: const [
      '通知',
      '公告',
      '新闻',
      '信息门户',
      '订阅',
      '收藏',
      'info',
      'news',
    ],
    pageBuilder: (_) => const ThuKitNewsPage(),
  ),
  _InfoPortalEnhancedEntry(
    id: 'department',
    title: '院系与单位主页',
    subtitle: '院系子站门户、轮播横幅、院系栏目与收藏管理',
    icon: Icons.apartment_outlined,
    categories: const {
      ServiceCategory.campus,
      ServiceCategory.administration,
      ServiceCategory.academics,
    },
    keywords: const [
      '院系',
      '院系主页',
      '单位主页',
      '子站',
      '信息门户',
      '栏目',
      'department',
    ],
    pageBuilder: (_) => const InfoDepartmentPage(),
  ),
];

final List<_InfoPortalEnhancedEntry> _publicCampusEntries = [
  _InfoPortalEnhancedEntry(
    id: 'phonebook',
    title: '93001 校内电话查号',
    subtitle: '按部门、院系与生活服务查询校内办公及后勤电话',
    icon: Icons.call_outlined,
    categories: const {
      ServiceCategory.campus,
      ServiceCategory.life,
      ServiceCategory.administration,
    },
    keywords: const [
      '93001',
      '电话',
      '查号',
      '校内电话',
      '黄页',
      '通讯录',
      '后勤',
      'phonebook',
    ],
    pageBuilder: (_) => const PhonebookPage(),
  ),
  _InfoPortalEnhancedEntry(
    id: 'hospital-medicine',
    title: '校医院药品查询',
    subtitle: '校医院常用药品目录检索、挂号与报销直达',
    icon: Icons.medication_outlined,
    categories: const {ServiceCategory.life, ServiceCategory.campus},
    keywords: const [
      '校医院',
      '医院',
      '药品',
      '查药',
      '挂号',
      '报销',
      '医保',
      'hospital',
      'medicine',
    ],
    pageBuilder: (_) => const HospitalMedicinePage(),
  ),
  _InfoPortalEnhancedEntry(
    id: 'ecollection',
    title: '图书馆电子资源导航',
    subtitle: '数据库、电子期刊与电子书按学科和字母快速检索',
    icon: Icons.menu_book_outlined,
    categories: const {ServiceCategory.library, ServiceCategory.academics},
    keywords: const [
      '图书馆',
      '电子资源',
      '数据库',
      '期刊',
      '电子书',
      '文献',
      'ecollection',
      'library',
    ],
    pageBuilder: (_) => const EcollectionPage(),
  ),
  _InfoPortalEnhancedEntry(
    id: 'campus-webview-hub',
    title: '高危业务直达与 93001 公告',
    subtitle: '高危业务 WebView 直达入口与 93001 后勤公共公告',
    icon: Icons.open_in_browser_outlined,
    categories: const {
      ServiceCategory.campus,
      ServiceCategory.administration,
      ServiceCategory.life,
    },
    keywords: const [
      '高危业务',
      'webview',
      '直达',
      '93001',
      '公告',
      '后勤公告',
      '财务',
      'hub',
    ],
    pageBuilder: (_) => const CampusWebViewHubPage(),
  ),
  _InfoPortalEnhancedEntry(
    id: 'campus-extras',
    title: '校园扩展查询',
    subtitle: '校外电子资源、规章制度、教学楼教室、档案去向',
    icon: Icons.travel_explore_outlined,
    categories: const {
      ServiceCategory.campus,
      ServiceCategory.academics,
      ServiceCategory.administration,
    },
    keywords: const [
      '校园扩展',
      '校园综合服务',
      '校外电子资源',
      '规章制度',
      '教学楼',
      '教室',
      '档案去向',
      'campusExtras',
    ],
    pageBuilder: (_) => const PublicCampusServicePage(
      kind: PublicCampusServiceKind.campusExtras,
    ),
  ),
];

class _LinkedInfoPortalSection extends StatefulWidget {
  const _LinkedInfoPortalSection({
    super.key,
    this.searchQuery = '',
    this.allowedGroups,
    this.onOpen,
  });

  final String searchQuery;
  final Set<InfoPortalGroup>? allowedGroups;
  final ValueChanged<InfoPortalServiceSpec>? onOpen;

  @override
  State<_LinkedInfoPortalSection> createState() =>
      _LinkedInfoPortalSectionState();
}

class _LinkedInfoPortalSectionState extends State<_LinkedInfoPortalSection> {
  static const int _collapsedItemLimit = 6;

  InfoPortalGroup? _selectedGroup = InfoPortalGroup.academics;
  InfoPortalGroup? _searchScopedGroup;
  bool _hasExplicitSearchGroup = false;
  final Set<String> _collapsedGroupKeys = <String>{};

  @override
  void didUpdateWidget(covariant _LinkedInfoPortalSection oldWidget) {
    super.didUpdateWidget(oldWidget);
    final oldTrimmed = oldWidget.searchQuery.trim();
    final newTrimmed = widget.searchQuery.trim();
    if (oldTrimmed != newTrimmed && newTrimmed.isEmpty) {
      _hasExplicitSearchGroup = false;
      _searchScopedGroup = null;
    }
    final allowed = widget.allowedGroups;
    if (allowed != null &&
        _selectedGroup != null &&
        !allowed.contains(_selectedGroup)) {
      _selectedGroup = allowed.length == 1 ? allowed.first : null;
    }
  }

  List<InfoPortalGroup> get _visibleGroups {
    final allowed = widget.allowedGroups;
    if (allowed == null) return InfoPortalGroup.values;
    return [
      for (final group in InfoPortalGroup.values)
        if (allowed.contains(group)) group,
    ];
  }

  InfoPortalGroup? get _effectiveGroup {
    final visible = _visibleGroups;
    if (visible.length == 1) {
      return visible.first;
    }
    if (widget.searchQuery.trim().isNotEmpty) {
      final candidate = _hasExplicitSearchGroup ? _searchScopedGroup : null;
      return candidate != null && visible.contains(candidate)
          ? candidate
          : null;
    }
    return _selectedGroup != null && visible.contains(_selectedGroup)
        ? _selectedGroup
        : null;
  }

  void _selectGroup(InfoPortalGroup? group) {
    setState(() {
      if (widget.searchQuery.trim().isNotEmpty) {
        _hasExplicitSearchGroup = true;
        _searchScopedGroup = group;
      } else {
        _selectedGroup = group;
      }
    });
  }

  void _handleOpen(InfoPortalServiceSpec spec) {
    final customOpen = widget.onOpen;
    if (customOpen != null) {
      customOpen(spec);
      return;
    }
    openInfoPortalService(context, spec);
  }

  @override
  Widget build(BuildContext context) {
    final visibleGroups = _visibleGroups;
    if (visibleGroups.isEmpty) {
      return const SizedBox.shrink();
    }
    final normalizedQuery = widget.searchQuery.trim().toLowerCase();
    final scopedAll = allInfoPortalServices
        .where(
          (spec) =>
              visibleGroups.contains(spec.group) &&
              spec.matchesQuery(normalizedQuery),
        )
        .toList(growable: false);
    if (scopedAll.isEmpty) {
      return const SizedBox.shrink();
    }

    final activeGroup = _effectiveGroup;
    final rawEntries = activeGroup == null
        ? scopedAll
        : scopedAll
              .where((spec) => spec.group == activeGroup)
              .toList(growable: false);
    // Push web shortcuts that already have a native page to the end.
    final entries = <InfoPortalServiceSpec>[
      ...rawEntries.where(
        (spec) => !_nativeDuplicatedPortalIds.contains(spec.destinationId),
      ),
      ...rawEntries.where(
        (spec) => _nativeDuplicatedPortalIds.contains(spec.destinationId),
      ),
    ];
    final groupKey = activeGroup?.name ?? 'all';
    final isSearching = normalizedQuery.isNotEmpty;
    final isExpanded = isSearching || !_collapsedGroupKeys.contains(groupKey);
    final hiddenCount = entries.length > _collapsedItemLimit
        ? entries.length - _collapsedItemLimit
        : 0;
    final visibleEntries = (!isExpanded && hiddenCount > 0)
        ? entries.take(_collapsedItemLimit).toList(growable: false)
        : entries;

    final theme = Theme.of(context);
    final colors = theme.colorScheme;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        Row(
          children: [
            Icon(Icons.public_rounded, size: 18, color: colors.primary),
            const SizedBox(width: ThudoSpacing.xs),
            Text(
              '信息门户免登录直达',
              style: theme.textTheme.titleMedium?.copyWith(
                fontWeight: FontWeight.w600,
              ),
            ),
            const SizedBox(width: ThudoSpacing.xs),
            ThudoStatusPill(
              label: '${entries.length}',
              tone: ThudoStatusTone.neutral,
              compact: true,
            ),
            const SizedBox(width: 6),
            const ThudoStatusPill(
              label: '网页直达',
              tone: ThudoStatusTone.neutral,
              variant: ThudoPillVariant.outlined,
              compact: true,
            ),
          ],
        ),
        const SizedBox(height: 2),
        Text(
          '清华信息门户官方高频入口，自动同步校园登录态直达全屏安全页',
          style: theme.textTheme.bodySmall?.copyWith(
            color: colors.onSurfaceVariant,
          ),
        ),
        if (visibleGroups.length > 1) ...[
          const SizedBox(height: ThudoSpacing.sm),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: DecoratedBox(
              decoration: BoxDecoration(
                color: colors.surfaceContainerLow,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(
                  color: colors.outlineVariant.withValues(alpha: 0.55),
                ),
              ),
              child: Padding(
                padding: const EdgeInsets.all(4),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    ThudoButton(
                      key: const ValueKey<String>('portal-group-all'),
                      variant: activeGroup == null
                          ? FButtonVariant.primary
                          : FButtonVariant.ghost,
                      size: FButtonSizeVariant.sm,
                      mainAxisSize: MainAxisSize.min,
                      selected: activeGroup == null,
                      onPress: () => _selectGroup(null),
                      prefix: const Icon(Icons.apps_rounded, size: 15),
                      child: const Text('全部'),
                    ),
                    for (final group in visibleGroups) ...[
                      const SizedBox(width: 4),
                      ThudoButton(
                        key: ValueKey<String>('portal-group-${group.name}'),
                        variant: activeGroup == group
                            ? FButtonVariant.primary
                            : FButtonVariant.ghost,
                        size: FButtonSizeVariant.sm,
                        mainAxisSize: MainAxisSize.min,
                        selected: activeGroup == group,
                        onPress: () => _selectGroup(group),
                        prefix: Icon(group.icon, size: 15),
                        child: Text(group.label),
                      ),
                    ],
                  ],
                ),
              ),
            ),
          ),
        ],
        const SizedBox(height: ThudoSpacing.sm),
        if (entries.isEmpty)
          ThudoSurface(
            tone: ThudoSurfaceTone.subtle,
            padding: const EdgeInsets.symmetric(
              horizontal: ThudoSpacing.md,
              vertical: ThudoSpacing.md,
            ),
            child: Text(
              '当前分类下暂无匹配的门户入口，可切换到“全部”查看其余结果',
              style: theme.textTheme.bodySmall?.copyWith(
                color: colors.onSurfaceVariant,
              ),
            ),
          )
        else ...[
          ThudoCardGrid(
            minCardWidth: 230,
            gap: ThudoSpacing.sm,
            equalHeights: true,
            perRowHeights: true,
            children: [
              for (final spec in visibleEntries)
                _LinkedPortalServiceTile(
                  key: ValueKey<String>('portal-service-${spec.destinationId}'),
                  spec: spec,
                  showWebBadge: _nativeDuplicatedPortalIds.contains(
                    spec.destinationId,
                  ),
                  onTap: () => _handleOpen(spec),
                ),
            ],
          ),
          if (!isSearching && hiddenCount > 0) ...[
            const SizedBox(height: 10),
            Row(
              children: [
                Expanded(
                  child: Divider(
                    height: 1,
                    color: colors.outlineVariant.withValues(alpha: 0.45),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 10),
                  child: ThudoButton(
                    variant: FButtonVariant.outline,
                    size: FButtonSizeVariant.sm,
                    mainAxisSize: MainAxisSize.min,
                    prefix: Icon(
                      isExpanded
                          ? Icons.expand_less_rounded
                          : Icons.expand_more_rounded,
                      size: 16,
                    ),
                    onPress: () {
                      setState(() {
                        if (isExpanded) {
                          _collapsedGroupKeys.add(groupKey);
                        } else {
                          _collapsedGroupKeys.remove(groupKey);
                        }
                      });
                    },
                    child: Text(
                      isExpanded ? '收起部分入口' : '展开其余 $hiddenCount 项',
                    ),
                  ),
                ),
                Expanded(
                  child: Divider(
                    height: 1,
                    color: colors.outlineVariant.withValues(alpha: 0.45),
                  ),
                ),
              ],
            ),
          ],
        ],
      ],
    );
  }
}

class _LinkedPortalServiceTile extends StatelessWidget {
  const _LinkedPortalServiceTile({
    super.key,
    required this.spec,
    required this.showWebBadge,
    required this.onTap,
  });

  final InfoPortalServiceSpec spec;
  final bool showWebBadge;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final isDark = theme.brightness == Brightness.dark;
    final accent = _domainAccentForPortalGroup(context, spec.group);

    return Semantics(
      container: true,
      button: true,
      label: showWebBadge ? '${spec.title}（已有原生页）' : spec.title,
      child: Material(
        color: colors.surface.withValues(alpha: isDark ? 0.14 : 0.30),
        shape: RoundedRectangleBorder(
          borderRadius: ThudoRadius.medium,
          side: BorderSide(
            color: colors.outlineVariant.withValues(alpha: isDark ? 0.65 : 0.8),
            width: 1,
          ),
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(
              horizontal: ThudoSpacing.md,
              vertical: ThudoSpacing.sm,
            ),
            child: Row(
              children: [
                _DomainIconBadge(
                  icon: spec.icon,
                  accent: accent,
                  size: 36,
                  iconSize: 18,
                ),
                const SizedBox(width: ThudoSpacing.sm),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Row(
                        children: [
                          Flexible(
                            child: Text(
                              spec.title,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: theme.textTheme.titleSmall?.copyWith(
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                          const SizedBox(width: 6),
                          if (showWebBadge)
                            const ThudoStatusPill(
                              label: '已有原生页',
                              tone: ThudoStatusTone.neutral,
                              variant: ThudoPillVariant.outlined,
                              compact: true,
                            )
                          else if (spec.isSsoRoaming)
                            ThudoStatusPill(
                              label: '免登录',
                              customColor: accent,
                              variant: ThudoPillVariant.tonal,
                              compact: true,
                            )
                          else
                            ThudoStatusPill(
                              label: '网页',
                              customColor: accent,
                              variant: ThudoPillVariant.outlined,
                              compact: true,
                            ),
                        ],
                      ),
                      const SizedBox(height: 2),
                      Text(
                        spec.subtitle,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: colors.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: ThudoSpacing.xs),
                Container(
                  width: 22,
                  height: 22,
                  decoration: BoxDecoration(
                    color: accent.withValues(alpha: isDark ? 0.16 : 0.10),
                    borderRadius: ThudoRadius.pillRadius,
                    border: Border.all(
                      color: accent.withValues(alpha: isDark ? 0.30 : 0.22),
                      width: 0.75,
                    ),
                  ),
                  alignment: Alignment.center,
                  child: Icon(
                    Icons.north_east_rounded,
                    size: 12.5,
                    color: accent,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _InfoPortalEnhancedSection extends StatelessWidget {
  const _InfoPortalEnhancedSection({
    super.key,
    required this.entries,
    this.title = '信息门户增强服务',
    this.subtitle = '原生直连信息门户工作台、校园活动日程与全量应用导航通讯录',
    this.badgeLabel = '原生',
    this.headerIcon = Icons.auto_awesome_outlined,
    this.entryKeyPrefix = 'info-portal-enhanced-',
  });

  final List<_InfoPortalEnhancedEntry> entries;
  final String title;
  final String subtitle;
  final String badgeLabel;
  final IconData headerIcon;
  final String entryKeyPrefix;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        Row(
          children: [
            Icon(headerIcon, size: 18, color: colors.primary),
            const SizedBox(width: ThudoSpacing.xs),
            Text(
              title,
              style: theme.textTheme.titleMedium?.copyWith(
                fontWeight: FontWeight.w600,
              ),
            ),
            const SizedBox(width: ThudoSpacing.xs),
            ThudoStatusPill(
              label: '${entries.length}',
              tone: ThudoStatusTone.neutral,
              compact: true,
            ),
            const SizedBox(width: 6),
            ThudoStatusPill(
              label: badgeLabel,
              tone: ThudoStatusTone.primary,
              compact: true,
            ),
          ],
        ),
        const SizedBox(height: 2),
        Text(
          subtitle,
          style: theme.textTheme.bodySmall?.copyWith(
            color: colors.onSurfaceVariant,
          ),
        ),
        const SizedBox(height: ThudoSpacing.sm),
        ThudoCardGrid(
          minCardWidth: 260,
          maxColumns: 3,
          gap: ThudoSpacing.sm,
          equalHeights: true,
          children: [
            for (final entry in entries)
              Builder(
                builder: (context) {
                  final accent = _domainAccentForEntry(context, entry);
                  return Semantics(
                    container: true,
                    button: true,
                    label: entry.title,
                    child: ThudoSurface(
                      key: ValueKey<String>('$entryKeyPrefix${entry.id}'),
                      onTap: () => Navigator.of(context).push(
                        MaterialPageRoute<void>(builder: entry.pageBuilder),
                      ),
                      padding: const EdgeInsets.symmetric(
                        horizontal: ThudoSpacing.md,
                        vertical: ThudoSpacing.sm,
                      ),
                      borderRadius: ThudoRadius.medium,
                      child: Row(
                        children: [
                          _DomainIconBadge(
                            icon: entry.icon,
                            accent: accent,
                            size: 38,
                            iconSize: 20,
                          ),
                          const SizedBox(width: ThudoSpacing.sm),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Row(
                                  children: [
                                    Flexible(
                                      child: Text(
                                        entry.title,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: theme.textTheme.titleSmall
                                            ?.copyWith(
                                              fontWeight: FontWeight.w600,
                                            ),
                                      ),
                                    ),
                                    const SizedBox(width: 6),
                                    ThudoStatusPill(
                                      label: badgeLabel,
                                      customColor: accent,
                                      variant: ThudoPillVariant.tonal,
                                      compact: true,
                                    ),
                                  ],
                                ),
                                const SizedBox(height: 2),
                                Text(
                                  entry.subtitle,
                                  maxLines: 2,
                                  overflow: TextOverflow.ellipsis,
                                  style: theme.textTheme.bodySmall?.copyWith(
                                    color: colors.onSurfaceVariant,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(width: ThudoSpacing.xs),
                          Icon(
                            Icons.chevron_right_rounded,
                            size: 18,
                            color: colors.onSurfaceVariant.withValues(
                              alpha: 0.7,
                            ),
                          ),
                        ],
                      ),
                    ),
                  );
                },
              ),
          ],
        ),
      ],
    );
  }
}

Color _domainAccentForCategory(BuildContext context, ServiceCategory category) {
  final isDark = Theme.of(context).brightness == Brightness.dark;
  return switch (category) {
    // Teaching purple/indigo
    ServiceCategory.academics =>
      isDark ? const Color(0xFFA794FF) : const Color(0xFF6B4EFF),
    // Life emerald
    ServiceCategory.life =>
      isDark ? const Color(0xFF4ADE80) : const Color(0xFF0E9F6E),
    // Research/library info blue
    ServiceCategory.library || ServiceCategory.connectivity =>
      isDark ? const Color(0xFF38BDF8) : const Color(0xFF0284C7),
    // Administration slate/teal
    ServiceCategory.administration || ServiceCategory.campus =>
      isDark ? const Color(0xFF2DD4BF) : const Color(0xFF0D9488),
    ServiceCategory.other =>
      isDark ? const Color(0xFF94A3B8) : const Color(0xFF64748B),
  };
}

Color _domainAccentForService(BuildContext context, ServiceItem service) {
  final isDark = Theme.of(context).brightness == Brightness.dark;
  if (service.id.startsWith('finance_') || service.id == 'campus_card') {
    // Finance amber
    return isDark ? const Color(0xFFFBBF24) : const Color(0xFFD97706);
  }
  return _domainAccentForCategory(context, service.category);
}

Color _domainAccentForEntry(
  BuildContext context,
  _InfoPortalEnhancedEntry entry,
) {
  final isDark = Theme.of(context).brightness == Brightness.dark;
  return switch (entry.id) {
    // Teaching purple/indigo
    'events' => isDark ? const Color(0xFFA794FF) : const Color(0xFF6B4EFF),
    // Life emerald
    'hospital-medicine' =>
      isDark ? const Color(0xFF4ADE80) : const Color(0xFF0E9F6E),
    // Finance amber
    'campus-webview-hub' =>
      isDark ? const Color(0xFFFBBF24) : const Color(0xFFD97706),
    // Research/library info blue
    'ecollection' || 'directory' || 'info-news' =>
      isDark ? const Color(0xFF38BDF8) : const Color(0xFF0284C7),
    // Administration slate/teal
    'workbench' || 'service-hall' || 'phonebook' =>
      isDark ? const Color(0xFF2DD4BF) : const Color(0xFF0D9488),
    _ => _domainAccentForCategory(
      context,
      entry.categories.isNotEmpty
          ? entry.categories.first
          : ServiceCategory.campus,
    ),
  };
}

Color _domainAccentForPortalGroup(BuildContext context, InfoPortalGroup group) {
  final isDark = Theme.of(context).brightness == Brightness.dark;
  return switch (group) {
    // Teaching purple/indigo
    InfoPortalGroup.academics =>
      isDark ? const Color(0xFFA794FF) : const Color(0xFF6B4EFF),
    // Finance amber
    InfoPortalGroup.finance =>
      isDark ? const Color(0xFFFBBF24) : const Color(0xFFD97706),
    // Life emerald
    InfoPortalGroup.campusLife =>
      isDark ? const Color(0xFF4ADE80) : const Color(0xFF0E9F6E),
    // Research/library info blue
    InfoPortalGroup.digitalAndResearch =>
      isDark ? const Color(0xFF38BDF8) : const Color(0xFF0284C7),
  };
}

class _DomainIconBadge extends StatelessWidget {
  const _DomainIconBadge({
    required this.icon,
    required this.accent,
    this.size = 36,
    this.iconSize = 18,
  });

  final IconData icon;
  final Color accent;
  final double size;
  final double iconSize;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            accent.withValues(alpha: isDark ? 0.26 : 0.16),
            accent.withValues(alpha: isDark ? 0.12 : 0.07),
          ],
        ),
        borderRadius: ThudoRadius.small,
        border: Border.all(
          color: accent.withValues(alpha: isDark ? 0.34 : 0.22),
          width: 0.9,
        ),
      ),
      alignment: Alignment.center,
      child: Icon(icon, size: iconSize, color: accent),
    );
  }
}
