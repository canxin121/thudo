import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:forui/forui.dart';

import 'package:thudo/core/core.dart';
import 'package:thudo/data/service_catalog_repository.dart';

import 'peer_service_registry.dart';
import 'service_models.dart';
import 'widgets/service_card.dart';
import 'widgets/service_category_filter.dart';
import 'widgets/service_state_views.dart';
import 'widgets/unified_extra_services_section.dart';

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
  late ServiceCategory? _selectedCategory = widget.initialCategory;
  final TextEditingController _searchController = TextEditingController();
  String _searchQuery = '';
  late ServiceCatalogState _repositoryState = widget.state;
  var _loadGeneration = 0;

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
    if (service.id == 'laundry') {
      if (widget.onOpenLaundry != null) {
        return widget.onOpenLaundry;
      }
      if (widget.onPeerServiceTap != null) {
        return () => widget.onPeerServiceTap!(service);
      }
      return null;
    }
    if (peerIds.contains(service.id)) {
      if (widget.onPeerServiceTap != null) {
        return () => widget.onPeerServiceTap!(service);
      }
      return () => openPeerService(
        context,
        service.id,
        onOpenLaundry: widget.onOpenLaundry,
      );
    }
    if (widget.onServiceTap == null) {
      return null;
    }
    return () => widget.onServiceTap!(service);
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
    final hasMatchingPortalServices =
        widget.showPortalServices &&
        allInfoPortalServices.any((spec) => spec.matchesQuery(query));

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
                    const SizedBox(height: ThudoSpacing.lg),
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
                if (categories.isNotEmpty) ...[
                  const SizedBox(height: ThudoSpacing.xl),
                  ServiceCategoryFilter(
                    categories: categories,
                    selectedCategory: selectedCategory,
                    onChanged: _selectCategory,
                  ),
                ],
                const SizedBox(height: ThudoSpacing.xl),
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
                    const SizedBox(height: ThudoSpacing.md),
                  ] else if (backendState case ServiceCatalogErrorState(
                    :final message,
                  )) ...[
                    _CatalogStatusNotice.error(
                      message: message.trim().isEmpty
                          ? '部分核心校园服务暂时不可用'
                          : message,
                      onRetry: _retryCallback,
                    ),
                    const SizedBox(height: ThudoSpacing.md),
                  ],
                  if (filteredServices.isEmpty && !hasMatchingPortalServices)
                    _StateSurface(
                      child: ServiceEmptyState(
                        title: widget.filteredEmptyTitle,
                        message: query.isNotEmpty
                            ? '换个关键词或分类试试'
                            : widget.filteredEmptyMessage,
                      ),
                    )
                  else if (filteredServices.isNotEmpty)
                    _ServiceGrid(
                      services: filteredServices,
                      tapHandlerFor: (service) =>
                          _tapHandlerFor(service, peerIds),
                      previewBuilder: widget.previewBuilder,
                    ),
                ],
                if (widget.showPortalServices &&
                    (query.isEmpty || hasMatchingPortalServices)) ...[
                  const SizedBox(height: ThudoSpacing.xxl),
                  InfoPortalServicesSection(
                    key: const ValueKey<String>('info-portal-services-section'),
                    searchQuery: _searchQuery,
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

class _ServiceGrid extends StatelessWidget {
  const _ServiceGrid({
    required this.services,
    required this.tapHandlerFor,
    required this.previewBuilder,
  });

  final List<ServiceItem> services;
  final VoidCallback? Function(ServiceItem) tapHandlerFor;
  final Widget? Function(BuildContext, ServiceItem)? previewBuilder;

  @override
  Widget build(BuildContext context) {
    return ThudoCardGrid(
      gap: serviceCardGridGap,
      equalHeights: true,
      children: [
        for (final service in services)
          ServiceCard(
            key: ValueKey(service.id),
            service: service,
            preview: previewBuilder?.call(context, service),
            onTap: tapHandlerFor(service),
          ),
      ],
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
