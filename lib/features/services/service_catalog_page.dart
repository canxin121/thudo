import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:forui/forui.dart';

import 'package:thudo/core/core.dart';
import 'package:thudo/data/service_catalog_repository.dart';

import '../info_portal/info_events_page.dart';
import '../info_portal/info_portal_directory_page.dart';
import '../info_portal/info_workbench_page.dart';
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
                  if (filteredServices.isEmpty &&
                      !hasMatchingPortalServices &&
                      !hasMatchingEnhancedPortal)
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
                if (widget.showPortalServices && hasMatchingEnhancedPortal) ...[
                  const SizedBox(height: ThudoSpacing.xxl),
                  _InfoPortalEnhancedSection(
                    key: const ValueKey<String>('info-portal-enhanced-section'),
                    entries: matchingEnhancedEntries,
                  ),
                ],
                if (widget.showPortalServices &&
                    hasMatchingPortalServices) ...[
                  const SizedBox(height: ThudoSpacing.xxl),
                  _LinkedInfoPortalSection(
                    key: const ValueKey<String>('info-portal-services-section'),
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
  InfoPortalGroup? _selectedGroup = InfoPortalGroup.academics;
  InfoPortalGroup? _searchScopedGroup;
  bool _hasExplicitSearchGroup = false;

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
    final entries = activeGroup == null
        ? scopedAll
        : scopedAll
              .where((spec) => spec.group == activeGroup)
              .toList(growable: false);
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
            Container(
              padding: const EdgeInsets.symmetric(
                horizontal: ThudoSpacing.xs,
                vertical: 2,
              ),
              decoration: BoxDecoration(
                color: colors.secondaryContainer.withValues(alpha: 0.7),
                borderRadius: ThudoRadius.pillRadius,
              ),
              child: Text(
                '${entries.length}',
                style: theme.textTheme.labelSmall?.copyWith(
                  color: colors.onSecondaryContainer,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 4),
        Text(
          '清华信息门户官方高频入口，自动同步校园登录态直达全屏安全页',
          style: theme.textTheme.bodySmall?.copyWith(
            color: colors.onSurfaceVariant,
          ),
        ),
        if (visibleGroups.length > 1) ...[
          const SizedBox(height: ThudoSpacing.md),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: [
                ThudoButton(
                  key: const ValueKey<String>('portal-group-all'),
                  variant: activeGroup == null
                      ? FButtonVariant.primary
                      : FButtonVariant.outline,
                  size: FButtonSizeVariant.sm,
                  mainAxisSize: MainAxisSize.min,
                  selected: activeGroup == null,
                  onPress: () => _selectGroup(null),
                  prefix: const Icon(Icons.apps_rounded, size: 16),
                  child: const Text('全部'),
                ),
                for (final group in visibleGroups) ...[
                  const SizedBox(width: 8),
                  ThudoButton(
                    key: ValueKey<String>('portal-group-${group.name}'),
                    variant: activeGroup == group
                        ? FButtonVariant.primary
                        : FButtonVariant.outline,
                    size: FButtonSizeVariant.sm,
                    mainAxisSize: MainAxisSize.min,
                    selected: activeGroup == group,
                    onPress: () => _selectGroup(group),
                    prefix: Icon(group.icon, size: 16),
                    child: Text(group.label),
                  ),
                ],
              ],
            ),
          ),
        ],
        const SizedBox(height: ThudoSpacing.md),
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
        else
          ThudoCardGrid(
            minCardWidth: 230,
            gap: ThudoSpacing.sm,
            equalHeights: true,
            children: [
              for (final spec in entries)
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
    final accent = serviceCategoryAccent(context, spec.group.accentCategory);

    return Semantics(
      container: true,
      button: true,
      label: showWebBadge ? '${spec.title}（网页版）' : spec.title,
      child: ThudoSurface(
        onTap: onTap,
        padding: const EdgeInsets.symmetric(
          horizontal: ThudoSpacing.md,
          vertical: ThudoSpacing.sm,
        ),
        borderRadius: ThudoRadius.medium,
        child: Row(
          children: [
            Container(
              width: 36,
              height: 36,
              decoration: BoxDecoration(
                color: accent.withValues(alpha: 0.12),
                borderRadius: ThudoRadius.small,
              ),
              alignment: Alignment.center,
              child: Icon(spec.icon, size: 18, color: accent),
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
                      if (showWebBadge) ...[
                        const SizedBox(width: 6),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 5,
                            vertical: 1,
                          ),
                          decoration: BoxDecoration(
                            color: colors.surfaceContainerHighest.withValues(
                              alpha: 0.85,
                            ),
                            borderRadius: ThudoRadius.pillRadius,
                            border: Border.all(
                              color: colors.outlineVariant.withValues(
                                alpha: 0.7,
                              ),
                            ),
                          ),
                          child: Text(
                            '网页版',
                            style: theme.textTheme.labelSmall?.copyWith(
                              fontSize: 10,
                              color: colors.onSurfaceVariant,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                      ],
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
            Icon(
              Icons.open_in_new_rounded,
              size: 16,
              color: colors.onSurfaceVariant.withValues(alpha: 0.7),
            ),
          ],
        ),
      ),
    );
  }
}

class _InfoPortalEnhancedSection extends StatelessWidget {
  const _InfoPortalEnhancedSection({super.key, required this.entries});

  final List<_InfoPortalEnhancedEntry> entries;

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
            Icon(Icons.auto_awesome_outlined, size: 18, color: colors.primary),
            const SizedBox(width: ThudoSpacing.xs),
            Text(
              '信息门户增强服务',
              style: theme.textTheme.titleMedium?.copyWith(
                fontWeight: FontWeight.w600,
              ),
            ),
            const SizedBox(width: ThudoSpacing.xs),
            Container(
              padding: const EdgeInsets.symmetric(
                horizontal: ThudoSpacing.xs,
                vertical: 2,
              ),
              decoration: BoxDecoration(
                color: colors.primaryContainer.withValues(alpha: 0.7),
                borderRadius: ThudoRadius.pillRadius,
              ),
              child: Text(
                '原生',
                style: theme.textTheme.labelSmall?.copyWith(
                  color: colors.onPrimaryContainer,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 4),
        Text(
          '原生直连信息门户工作台、校园活动日程与全量应用导航通讯录',
          style: theme.textTheme.bodySmall?.copyWith(
            color: colors.onSurfaceVariant,
          ),
        ),
        const SizedBox(height: ThudoSpacing.md),
        ThudoCardGrid(
          minCardWidth: 260,
          maxColumns: 3,
          gap: ThudoSpacing.sm,
          equalHeights: true,
          children: [
            for (final entry in entries)
              Semantics(
                container: true,
                button: true,
                label: entry.title,
                child: ThudoSurface(
                  key: ValueKey<String>('info-portal-enhanced-${entry.id}'),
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
                      Container(
                        width: 38,
                        height: 38,
                        decoration: BoxDecoration(
                          color: colors.primary.withValues(alpha: 0.12),
                          borderRadius: ThudoRadius.small,
                        ),
                        alignment: Alignment.center,
                        child: Icon(
                          entry.icon,
                          size: 20,
                          color: colors.primary,
                        ),
                      ),
                      const SizedBox(width: ThudoSpacing.sm),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(
                              entry.title,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: theme.textTheme.titleSmall?.copyWith(
                                fontWeight: FontWeight.w600,
                              ),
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
                        color: colors.onSurfaceVariant.withValues(alpha: 0.7),
                      ),
                    ],
                  ),
                ),
              ),
          ],
        ),
      ],
    );
  }
}
