import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:forui/forui.dart';

import 'package:thudo/core/core.dart';
import 'package:thudo/data/service_catalog_repository.dart';

import '../info_portal/info_events_page.dart';
import '../info_portal/info_portal_directory_page.dart';
import '../info_portal/info_service_hall_page.dart';
import '../public_campus/ecollection_page.dart';
import '../public_campus/hospital_medicine_page.dart';
import '../public_campus/phonebook_page.dart';
import 'extra_campus_services_page.dart';
import '../academic_extra/academic_extra_page.dart'
    show StudentStatusAndGraduationPage;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../state/student_capabilities_controller.dart';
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
  Timer? _searchDebounce;
  String _searchQuery = '';
  late ServiceCatalogState _repositoryState = widget.state;
  List<ServiceItem> _cachedCoreServices = const <ServiceItem>[];
  var _loadGeneration = 0;

  void _syncCachedCoreServices(ServiceCatalogState state) {
    if (state is ServiceCatalogReadyState && state.services.isNotEmpty) {
      _cachedCoreServices = state.services;
    }
  }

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

  void _onSearchChanged(String value) {
    _searchDebounce?.cancel();
    if (value.isEmpty) {
      if (_searchQuery.isNotEmpty) {
        setState(() => _searchQuery = '');
      }
      return;
    }
    _searchDebounce = Timer(const Duration(milliseconds: 180), () {
      if (!mounted) return;
      if (_searchQuery != value) {
        setState(() => _searchQuery = value);
      }
    });
  }

  @override
  void dispose() {
    _searchDebounce?.cancel();
    _searchController.dispose();
    super.dispose();
  }

  @override
  void initState() {
    super.initState();
    _syncCachedCoreServices(_state);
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
      _syncCachedCoreServices(_repositoryState);
      if (widget.repository != null) {
        unawaited(_loadRepository());
      }
    } else if (widget.repository == null) {
      _repositoryState = widget.state;
      _syncCachedCoreServices(_repositoryState);
    }
  }

  ({List<ServiceItem> services, Set<String> peerIds}) _mergeServices(
    ServiceCatalogState backendState,
  ) {
    final coreServices = backendState is ServiceCatalogReadyState
        ? backendState.services
        : _cachedCoreServices;
    final merged = <ServiceItem>[];
    final seenIds = <String>{};
    final peerIds = <String>{};
    final useregCore = coreServices
        .where((item) => item.id == 'usereg')
        .firstOrNull;
    final hasTunetCore = coreServices.any((item) => item.id == 'tunet');

    for (final service in coreServices) {
      if (service.id == 'usereg' && hasTunetCore) {
        continue;
      }
      if (service.id == 'tunet' || (service.id == 'usereg' && !hasTunetCore)) {
        if (seenIds.add('tunet')) {
          final mergedCapabilities = <String>{
            ...service.capabilities,
            ...?useregCore?.capabilities,
          }.toList(growable: false);
          final mergedKeywords = <String>{
            ...service.keywords,
            ...?useregCore?.keywords,
            '校园网',
            '网络自助',
            '上网',
            '认证',
            'wifi',
            '流量',
            '在线设备',
            '计费',
            '网费',
            'tunet',
            'usereg',
          }.toList(growable: false);
          final mergedMetadata = <ServiceCapabilityMetadata>[
            ...service.capabilityMetadata,
            ...?useregCore?.capabilityMetadata,
          ];
          merged.add(
            ServiceItem(
              id: 'tunet',
              title: '校园网',
              summary: '校园网认证连接、账户余额、流量与在线终端管理',
              category: ServiceCategory.connectivity,
              icon: ServiceIcon.wifi,
              keywords: mergedKeywords,
              status: service.status,
              statusLabel: service.statusLabel,
              availability: service.availability,
              authenticationSource: service.authenticationSource,
              capabilities: mergedCapabilities,
              capabilityMetadata: mergedMetadata,
            ),
          );
        }
        continue;
      }
      if (service.id == 'registrar') {
        final caps = service.capabilities;
        final gradeCaps = <String>[
          if (caps.contains('read_grades')) 'read_grades',
          if (caps.contains('refresh')) 'refresh',
        ];
        final examCaps = <String>[
          if (caps.contains('read_exams')) 'read_exams',
          if (caps.contains('refresh')) 'refresh',
        ];
        if (seenIds.add('grades')) {
          merged.add(
            ServiceItem(
              id: 'grades',
              title: '考试成绩',
              summary: '查询课程成绩、绩点与中英文成绩单',
              category: ServiceCategory.academics,
              icon: ServiceIcon.grade,
              keywords: const [
                '教务', '成绩', '考试成绩', '绩点', 'gpa', '成绩单', 'grades', 'registrar',
              ],
              status: service.status,
              statusLabel: service.statusLabel,
              availability: service.availability,
              authenticationSource: service.authenticationSource,
              capabilities: gradeCaps.isEmpty ? const ['read_grades', 'refresh'] : gradeCaps,
              capabilityMetadata: service.capabilityMetadata,
            ),
          );
        }
        if (seenIds.add('exams')) {
          merged.add(
            ServiceItem(
              id: 'exams',
              title: '考试安排',
              summary: '查看考试日程、倒计时与考场座位',
              category: ServiceCategory.academics,
              icon: ServiceIcon.calendar,
              customIcon: Icons.event_note_outlined,
              keywords: const [
                '教务', '考试', '考试安排', '考场', '座位', '倒计时', 'exams', 'registrar',
              ],
              status: service.status,
              statusLabel: service.statusLabel,
              availability: service.availability,
              authenticationSource: service.authenticationSource,
              capabilities: examCaps.isEmpty ? const ['read_exams', 'refresh'] : examCaps,
              capabilityMetadata: service.capabilityMetadata,
            ),
          );
        }
        continue;
      }
      if (service.id == 'info' && seenIds.add('info')) {
        merged.add(
          ServiceItem(
            id: service.id,
            title: '信息门户',
            summary: '浏览校园公告资讯、站内消息与信息门户全站检索',
            category: service.category,
            icon: service.icon,
            customIcon: service.customIcon,
            keywords: <String>{
              ...service.keywords,
              '信息门户',
              '校园资讯',
              '站内消息',
              '消息',
              '全站检索',
              '全站搜索',
              '搜索',
            }.toList(growable: false),
            status: service.status,
            statusLabel: service.statusLabel,
            availability: service.availability,
            authenticationSource: service.authenticationSource,
            capabilities: service.capabilities,
            capabilityMetadata: service.capabilityMetadata,
          ),
        );
        continue;
      }
      if (service.id == 'classroom' && seenIds.add('classroom')) {
        merged.add(
          ServiceItem(
            id: service.id,
            title: service.title,
            summary: '查看空闲教室、教学楼研讨间与借用申请',
            category: service.category,
            icon: service.icon,
            customIcon: service.customIcon,
            keywords: <String>{
              ...service.keywords,
              '空教室',
              '空闲教室',
              '教学楼',
              '研讨间',
              '自习室',
              '借用',
              'study room',
            }.toList(growable: false),
            status: service.status,
            statusLabel: service.statusLabel,
            availability: service.availability,
            authenticationSource: service.authenticationSource,
            capabilities: service.capabilities,
            capabilityMetadata: service.capabilityMetadata,
          ),
        );
        continue;
      }
      if (seenIds.add(service.id)) {
        merged.add(service);
      }
    }
    final hasLibraryCard = seenIds.contains('library');
    for (final rawService in widget.peerServices) {
      // Deduplicate services already covered by a primary card or in-page tab:
      // - `extra_library_traffic` duplicates real-time headcount on `library`.
      // - `sports_my_records` is already a tab inside `SportsPage`.
      // - `extra_discover_library_account` is integrated inside `extra_discover`.
      if (hiddenCatalogServiceIds.contains(rawService.id)) continue;
      if (rawService.id == 'extra_library_traffic' && hasLibraryCard) continue;
      final service = rawService.id == 'sports_availability'
          ? ServiceItem(
              id: rawService.id,
              title: '体育场馆',
              summary: rawService.summary,
              category: rawService.category,
              icon: rawService.icon,
              customIcon: rawService.customIcon,
              keywords: [
                ...rawService.keywords,
                if (rawService.title != '体育场馆') rawService.title,
              ],
              status: rawService.status,
              statusLabel: rawService.statusLabel,
              availability: rawService.availability,
              authenticationSource: rawService.authenticationSource,
              capabilities: rawService.capabilities,
              capabilityMetadata: rawService.capabilityMetadata,
            )
          : rawService;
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

  bool _isCapabilityAllowed(WidgetRef? ref, String? capabilityId) {
    if (ref == null || capabilityId == null || capabilityId.isEmpty) {
      return true;
    }
    return ref.watch(featureAvailabilityProvider(capabilityId)).available;
  }

  @override
  Widget build(BuildContext context) {
    if (context.findAncestorWidgetOfExactType<UncontrolledProviderScope>() !=
        null) {
      return Consumer(
        builder: (context, ref, _) => _buildCatalogContent(context, ref),
      );
    }
    return _buildCatalogContent(context, null);
  }

  Widget _buildCatalogContent(BuildContext context, WidgetRef? ref) {
    final backendState = _state;
    final (:services, :peerIds) = _mergeServices(backendState);
    final availableServices = services
        .where(
          (service) =>
              _isCapabilityAllowed(ref, peerServiceCapabilityId(service.id)),
        )
        .toList(growable: false);
    final query = _searchQuery.trim().toLowerCase();
    final categories = _categoriesFor(availableServices);
    final selectedCategory = categories.contains(_selectedCategory)
        ? _selectedCategory
        : null;
    final filteredServices = availableServices
        .where((service) {
          if (selectedCategory != null &&
              service.category != selectedCategory) {
            return false;
          }
          return service.matchesSearch(query);
        })
        .toList(growable: false);
    final matchingPortalServices = widget.showPortalServices
        ? allInfoPortalServices
              .where(
                (spec) =>
                    !_nativeDuplicatedPortalIds.contains(spec.destinationId) &&
                    _isCapabilityAllowed(ref, spec.capabilityId) &&
                    (selectedCategory == null ||
                        spec.serviceCategory == selectedCategory) &&
                    spec.matchesQuery(query),
              )
              .toList(growable: false)
        : const <InfoPortalServiceSpec>[];
    final hasMatchingPortalServices = matchingPortalServices.isNotEmpty;
    final matchingCommonEntries = widget.showPortalServices
        ? <_InfoPortalEnhancedEntry>[
            for (final entry in [
              ..._infoPortalEnhancedEntries,
              ..._publicCampusEntries,
            ])
              if ((selectedCategory == null ||
                      entry.categories.contains(selectedCategory)) &&
                  entry.matchesQuery(query))
                entry,
          ]
        : const <_InfoPortalEnhancedEntry>[];
    final hasMatchingCommonEntries = matchingCommonEntries.isNotEmpty;

    final serviceById = <String, ServiceItem>{
      for (final service in availableServices) service.id: service,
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
                    LayoutBuilder(
                      builder: (context, constraints) {
                        final searchField =
                            ValueListenableBuilder<TextEditingValue>(
                              valueListenable: _searchController,
                              builder: (context, textValue, _) => ThudoTextField(
                                controller: _searchController,
                                onChanged: _onSearchChanged,
                                textInputAction: TextInputAction.search,
                                hint: '搜索校园服务、信息门户、选课、成绩单、访客报备、邮箱…',
                                prefixIcon: const Icon(
                                  Icons.search_rounded,
                                  size: 20,
                                ),
                                suffixIcon: textValue.text.isEmpty
                                    ? null
                                    : ThudoIconButton(
                                        tooltip: '清空搜索',
                                        icon: const Icon(
                                          Icons.close_rounded,
                                          size: 18,
                                        ),
                                        onPressed: () {
                                          _searchDebounce?.cancel();
                                          _searchController.clear();
                                          setState(() => _searchQuery = '');
                                        },
                                      ),
                              ),
                            );
                        final wide = constraints.maxWidth >= 720;
                        return Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            if (wide)
                              Row(
                                crossAxisAlignment: CrossAxisAlignment.center,
                                children: [
                                  ConstrainedBox(
                                    constraints: const BoxConstraints(
                                      maxWidth: 380,
                                    ),
                                    child: searchField,
                                  ),
                                  if (query.isEmpty &&
                                      selectedCategory == null &&
                                      recentServices.isNotEmpty) ...[
                                    const SizedBox(width: 14),
                                    Expanded(
                                      child: _RecentlyUsedStrip(
                                        services: recentServices,
                                        tapHandlerFor: (service) =>
                                            _tapHandlerFor(service, peerIds),
                                      ),
                                    ),
                                  ],
                                ],
                              )
                            else ...[
                              searchField,
                              if (query.isEmpty &&
                                  selectedCategory == null &&
                                  recentServices.isNotEmpty) ...[
                                const SizedBox(height: 8),
                                _RecentlyUsedStrip(
                                  services: recentServices,
                                  tapHandlerFor: (service) =>
                                      _tapHandlerFor(service, peerIds),
                                ),
                              ],
                            ],
                            if (categories.isNotEmpty) ...[
                              const SizedBox(height: ThudoSpacing.sm),
                              ServiceCategoryFilter(
                                categories: categories,
                                selectedCategory: selectedCategory,
                                onChanged: _selectCategory,
                              ),
                            ],
                          ],
                        );
                      },
                    ),
                    const SizedBox(height: ThudoSpacing.md),
                    if (services.isEmpty)
                      _EmptyCatalogStateView(
                        state: backendState,
                        onRetry: _retryCallback,
                      )
                    else ...[
                      ThudoAnimatedReveal(
                        visible:
                            backendState is ServiceCatalogLoadingState ||
                            backendState is ServiceCatalogErrorState,
                        child: switch (backendState) {
                          ServiceCatalogLoadingState() => const Padding(
                            padding: EdgeInsets.only(bottom: ThudoSpacing.sm),
                            child: _CatalogStatusNotice.loading(
                              message: '正在同步核心校园服务…',
                            ),
                          ),
                          ServiceCatalogErrorState(:final message) => Padding(
                            padding: const EdgeInsets.only(
                              bottom: ThudoSpacing.sm,
                            ),
                            child: _CatalogStatusNotice.error(
                              message: message.trim().isEmpty
                                  ? '部分核心校园服务暂时不可用'
                                  : message,
                              onRetry: _retryCallback,
                            ),
                          ),
                          _ => const SizedBox.shrink(),
                        },
                      ),
                      ThudoAnimatedSwitcher(
                        child:
                            filteredServices.isEmpty &&
                                !hasMatchingPortalServices &&
                                !hasMatchingCommonEntries
                            ? KeyedSubtree(
                                key: const ValueKey<String>(
                                  'catalog-filtered-empty',
                                ),
                                child: _StateSurface(
                                  child: ServiceEmptyState(
                                    title: widget.filteredEmptyTitle,
                                    message: query.isNotEmpty
                                        ? '换个关键词或分类试试'
                                        : widget.filteredEmptyMessage,
                                  ),
                                ),
                              )
                            : Column(
                                key: ValueKey<String>(
                                  'catalog-grid-${selectedCategory?.name ?? 'all'}',
                                ),
                                crossAxisAlignment: CrossAxisAlignment.stretch,
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  if (glanceEntries.isNotEmpty)
                                    _LiveGlanceGrid(
                                      entries: glanceEntries,
                                      tapHandlerFor: (service) =>
                                          _tapHandlerFor(service, peerIds),
                                    ),
                                  if (staticServices.isNotEmpty ||
                                      hasMatchingCommonEntries ||
                                      hasMatchingPortalServices) ...[
                                    if (glanceEntries.isNotEmpty)
                                      const SizedBox(height: ThudoSpacing.sm),
                                    _UnifiedServiceTilesGrid(
                                      key: const ValueKey<String>(
                                        'info-portal-services-section',
                                      ),
                                      services: staticServices,
                                      enhancedEntries: matchingCommonEntries,
                                      portalEntries: matchingPortalServices,
                                      isFiltered:
                                          selectedCategory != null ||
                                          query.isNotEmpty,
                                      tapHandlerFor: (service) =>
                                          _tapHandlerFor(service, peerIds),
                                      onOpenPortal: widget.onPortalServiceTap,
                                    ),
                                  ],
                                ],
                              ),
                      ),
                    ],
                    if (services.isEmpty && hasMatchingPortalServices) ...[
                      const SizedBox(height: ThudoSpacing.md),
                      _UnifiedServiceTilesGrid(
                        key: const ValueKey<String>(
                          'info-portal-services-section',
                        ),
                        services: const [],
                        enhancedEntries: const [],
                        portalEntries: matchingPortalServices,
                        isFiltered:
                            selectedCategory != null || query.isNotEmpty,
                        tapHandlerFor: (service) =>
                            _tapHandlerFor(service, peerIds),
                        onOpenPortal: widget.onPortalServiceTap,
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
      setState(() {
        _repositoryState = ServiceCatalogState.ready(services);
        _syncCachedCoreServices(_repositoryState);
      });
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
            ThudoTappable(
              onTap: onRetry,
              semanticsLabel: '重试',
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
    final tokens = ThudoThemeExtension.of(context);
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
          child: Wrap(
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 6,
            runSpacing: 6,
            children: [
              for (final service in services)
                _RecentServiceChip(
                  icon: service.resolvedIcon,
                  label: serviceCardDisplayTitle(service),
                  backgroundColor: tokens.surfaceSubtle,
                  borderColor: scheme.outlineVariant.withValues(alpha: 0.55),
                  iconColor: scheme.onSurfaceVariant.withValues(alpha: 0.85),
                  textColor: scheme.onSurface,
                  onTap: tapHandlerFor(service),
                ),
            ],
          ),
        ),
      ],
    );
  }
}

class _RecentServiceChip extends StatelessWidget {
  const _RecentServiceChip({
    required this.icon,
    required this.label,
    required this.backgroundColor,
    required this.borderColor,
    required this.iconColor,
    required this.textColor,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final Color backgroundColor;
  final Color borderColor;
  final Color iconColor;
  final Color textColor;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Material(
      color: backgroundColor,
      shape: RoundedRectangleBorder(
        borderRadius: ThudoRadius.pillRadius,
        side: BorderSide(color: borderColor, width: 0.9),
      ),
      clipBehavior: Clip.antiAlias,
      child: ThudoTappable(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icon, size: 13.5, color: iconColor),
              const SizedBox(width: 5),
              Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.labelSmall?.copyWith(
                  color: textColor,
                  fontWeight: FontWeight.w500,
                ),
              ),
            ],
          ),
        ),
      ),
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
    return LayoutBuilder(
      builder: (context, constraints) {
        final maxWidth = constraints.maxWidth.isFinite
            ? constraints.maxWidth
            : MediaQuery.sizeOf(context).width;
        final allowTwoColumns = maxWidth >= 280;
        final isNarrow = maxWidth < 560;
        final gap = isNarrow ? 8.0 : 12.0;
        final columns = ((maxWidth + gap) / (240 + gap))
            .floor()
            .clamp(allowTwoColumns ? 2 : 1, 4)
            .clamp(1, entries.isEmpty ? 1 : entries.length);
        final estimatedCardWidth = columns <= 1
            ? maxWidth
            : (maxWidth - gap * (columns - 1)) / columns;
        final compact = estimatedCardWidth < 220;

        return ThudoCardGrid(
          minCardWidth: 240,
          minColumns: allowTwoColumns ? 2 : 1,
          maxColumns: 4,
          gap: gap,
          runGap: gap,
          equalHeights: true,
          perRowHeights: true,
          children: [
            for (final entry in entries)
              ServiceCard(
                key: ValueKey(entry.service.id),
                service: entry.service,
                compact: compact,
                preview: entry.preview,
                onTap: tapHandlerFor(entry.service),
              ),
          ],
        );
      },
    );
  }
}

class _UnifiedServiceTilesGrid extends StatefulWidget {
  const _UnifiedServiceTilesGrid({
    super.key,
    required this.services,
    required this.enhancedEntries,
    required this.portalEntries,
    required this.tapHandlerFor,
    this.isFiltered = false,
    this.onOpenPortal,
  });

  final List<ServiceItem> services;
  final List<_InfoPortalEnhancedEntry> enhancedEntries;
  final List<InfoPortalServiceSpec> portalEntries;
  final VoidCallback? Function(ServiceItem) tapHandlerFor;
  final bool isFiltered;
  final ValueChanged<InfoPortalServiceSpec>? onOpenPortal;

  @override
  State<_UnifiedServiceTilesGrid> createState() =>
      _UnifiedServiceTilesGridState();
}

class _UnifiedServiceTilesGridState extends State<_UnifiedServiceTilesGrid> {
  static const int _collapsedPortalLimit = 12;

  bool _expanded = false;

  void _handleOpenPortal(InfoPortalServiceSpec spec) {
    final customOpen = widget.onOpenPortal;
    if (customOpen != null) {
      customOpen(spec);
      return;
    }
    openInfoPortalService(context, spec);
  }

  @override
  Widget build(BuildContext context) {
    final totalCount =
        widget.services.length +
        widget.enhancedEntries.length +
        widget.portalEntries.length;
    if (totalCount == 0) return const SizedBox.shrink();

    final isExpanded = widget.isFiltered || _expanded;
    final hiddenCount = widget.portalEntries.length > _collapsedPortalLimit
        ? widget.portalEntries.length - _collapsedPortalLimit
        : 0;
    final visiblePortalEntries = (!isExpanded && hiddenCount > 0)
        ? widget.portalEntries.take(_collapsedPortalLimit).toList(growable: false)
        : widget.portalEntries;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        AnimatedSize(
          duration: ThudoMotion.durationOf(context, ThudoMotion.medium),
          curve: ThudoMotion.standard,
          alignment: Alignment.topCenter,
          child: LayoutBuilder(
            builder: (context, constraints) {
              final maxWidth = constraints.maxWidth.isFinite
                  ? constraints.maxWidth
                  : MediaQuery.sizeOf(context).width;
              final allowTwoColumns = maxWidth >= 280;
              const gap = 10.0;
              final visibleCount =
                  widget.services.length +
                  widget.enhancedEntries.length +
                  visiblePortalEntries.length;
              final columns = ((maxWidth + gap) / (205 + gap))
                  .floor()
                  .clamp(allowTwoColumns ? 2 : 1, 5)
                  .clamp(1, visibleCount == 0 ? 1 : visibleCount);
              final estimatedCardWidth = columns <= 1
                  ? maxWidth
                  : (maxWidth - gap * (columns - 1)) / columns;
              final compact = estimatedCardWidth < 200;

              return ThudoCardGrid(
                minCardWidth: 205,
                minColumns: allowTwoColumns ? 2 : 1,
                maxColumns: 5,
                gap: gap,
                equalHeights: true,
                perRowHeights: true,
                children: [
                  for (final service in widget.services)
                    ServiceCard(
                      key: ValueKey(service.id),
                      service: service,
                      compact: compact,
                      dense: true,
                      onTap: widget.tapHandlerFor(service),
                    ),
                  for (final entry in widget.enhancedEntries)
                    _CompactNativeBentoTile(
                      key: ValueKey<String>('${entry.keyPrefix}${entry.id}'),
                      icon: entry.icon,
                      accent: _domainAccentForEntry(context, entry),
                      title: entry.title,
                      subtitle: entry.subtitle,
                      compact: compact,
                      onTap: () => Navigator.of(context).push(
                        MaterialPageRoute<void>(builder: entry.pageBuilder),
                      ),
                    ),
                  for (final spec in visiblePortalEntries)
                    _LinkedPortalServiceTile(
                      key: ValueKey<String>(
                        'portal-service-${spec.destinationId}',
                      ),
                      spec: spec,
                      compact: compact,
                      onTap: () => _handleOpenPortal(spec),
                    ),
                ],
              );
            },
          ),
        ),
        if (!widget.isFiltered && hiddenCount > 0) ...[
          const SizedBox(height: 10),
          Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(minWidth: 120),
              child: ThudoButton(
                variant: FButtonVariant.outline,
                size: FButtonSizeVariant.sm,
                mainAxisSize: MainAxisSize.min,
                prefix: ThudoExpandChevron(expanded: isExpanded, size: 16),
                onPress: () => setState(() => _expanded = !_expanded),
                child: Text(
                  isExpanded ? '收起部分入口' : '展开其余 $hiddenCount 项',
                ),
              ),
            ),
          ),
        ],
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
    this.compact = false,
    this.onTap,
  });

  final IconData icon;
  final Color accent;
  final String title;
  final String subtitle;
  final bool compact;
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
        padding: compact
            ? const EdgeInsets.symmetric(horizontal: 10, vertical: 7)
            : const EdgeInsets.symmetric(
                horizontal: 12,
                vertical: 8,
              ),
        borderRadius: ThudoRadius.medium,
        child: Row(
          children: [
            _DomainIconBadge(
              icon: icon,
              accent: accent,
              size: compact ? 28 : 30,
              iconSize: compact ? 15 : 16,
            ),
            SizedBox(width: compact ? 8 : 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.titleSmall?.copyWith(
                      fontSize: compact ? 13 : null,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(height: 1),
                  Text(
                    subtitle,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.bodySmall?.copyWith(
                      fontSize: compact ? 11.5 : null,
                      color: colors.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
            ),
            SizedBox(width: compact ? 2 : ThudoSpacing.xs),
            Icon(
              Icons.chevron_right_rounded,
              size: compact ? 14 : 16,
              color: colors.onSurfaceVariant.withValues(alpha: 0.55),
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

/// Info Portal web shortcuts that already have a dedicated native page or
/// duplicate another shortcut's `yyfwid` in Thudo; hidden from catalog render.
const Set<String> _nativeDuplicatedPortalIds = <String>{
  'grad_course_selection',
  'undergrad_course_selection',
  'course_assessment',
  'major_curriculum_plan',
  'personal_study_plan',
  'student_status',
  'cet_admission_ticket',
  'graduation_clearance',
  'rain_classroom',
  'campus_mailbox',
  'campus_cloud_drive',
  'campus_events',
  'phone_directory',
  'campus_card_service',
  'work_study',
  'grad_funding_awards',
  'stipend_query',
  'finance_platform',
  'dorm_fee',
  'bank_account',
  'payment_info',
  'dorm_electricity_purchase',
  'seminar_room_booking',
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
    this.keyPrefix = 'info-portal-enhanced-',
  });

  final String id;
  final String title;
  final String subtitle;
  final IconData icon;
  final Set<ServiceCategory> categories;
  final List<String> keywords;
  final WidgetBuilder pageBuilder;
  final String keyPrefix;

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
    id: 'events',
    title: '活动日程',
    subtitle: '校园活动日程、讲座与答辩收藏',
    icon: Icons.event_note_outlined,
    categories: const {ServiceCategory.campus, ServiceCategory.academics},
    keywords: const ['活动', '日程', '校园活动', '讲座', '答辩', '收藏', 'events', 'hdrc'],
    pageBuilder: (_) => const InfoEventsPage(),
  ),
  _InfoPortalEnhancedEntry(
    id: 'department-guide',
    title: '院系服务与电话',
    subtitle: '按院系与部门查询办事窗口及办公电话',
    icon: Icons.apartment_outlined,
    categories: const {
      ServiceCategory.campus,
      ServiceCategory.administration,
    },
    keywords: const ['院系', '通讯录', '服务导引', '办公电话', '部门', 'directory'],
    pageBuilder: (_) => const InfoDepartmentGuidePage(),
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
];

final List<_InfoPortalEnhancedEntry> _publicCampusEntries = [
  _InfoPortalEnhancedEntry(
    id: 'phonebook',
    keyPrefix: 'public-campus-',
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
    keyPrefix: 'public-campus-',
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
    keyPrefix: 'public-campus-',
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
    id: 'student-status',
    keyPrefix: 'public-campus-',
    title: '学籍与毕业',
    subtitle: '学籍信息、四六级准考证、论文送审、答辩与毕业离校进度',
    icon: Icons.badge_outlined,
    categories: const {ServiceCategory.academics, ServiceCategory.administration},
    keywords: const [
      '学籍',
      '教务',
      '四六级',
      '准考证',
      '证件照',
      '办公时间',
      '论文',
      '送审',
      '答辩',
      '毕业',
      '离校',
      '预申请',
      'zhjw',
      'bylx',
    ],
    pageBuilder: (_) => const StudentStatusAndGraduationPage(),
  ),
  _InfoPortalEnhancedEntry(
    id: 'campus-rules',
    keyPrefix: 'public-campus-',
    title: '清华大学规章制度',
    subtitle: '校内规章制度与文件目录检索',
    icon: Icons.gavel_rounded,
    categories: const {ServiceCategory.administration, ServiceCategory.campus},
    keywords: const ['规章制度', '校规', '制度', '文件', 'regulations'],
    pageBuilder: (_) => const CampusRulesPage(),
  ),
  _InfoPortalEnhancedEntry(
    id: 'campus-archive',
    keyPrefix: 'public-campus-',
    title: '档案去向查询',
    subtitle: '个人人事档案状态与转递去向查询',
    icon: Icons.folder_shared_outlined,
    categories: const {ServiceCategory.administration, ServiceCategory.campus},
    keywords: const ['档案', '人事档案', '档案去向', '毕业档案', 'archive'],
    pageBuilder: (_) => const CampusArchivePage(),
  ),
];

class _LinkedPortalServiceTile extends StatelessWidget {
  const _LinkedPortalServiceTile({
    super.key,
    required this.spec,
    this.compact = false,
    required this.onTap,
  });

  final InfoPortalServiceSpec spec;
  final bool compact;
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
      label: spec.title,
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
        child: ThudoTappable(
          onTap: onTap,
          child: Padding(
            padding: compact
                ? const EdgeInsets.symmetric(horizontal: 10, vertical: 8)
                : const EdgeInsets.symmetric(
                    horizontal: ThudoSpacing.md,
                    vertical: 10,
                  ),
            child: Row(
              children: [
                _DomainIconBadge(
                  icon: spec.icon,
                  accent: accent,
                  size: compact ? 28 : 34,
                  iconSize: compact ? 15 : 17,
                ),
                SizedBox(width: compact ? 8 : 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        spec.title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.titleSmall?.copyWith(
                          fontSize: compact ? 13 : null,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      const SizedBox(height: 1),
                      Text(
                        spec.subtitle,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.bodySmall?.copyWith(
                          fontSize: compact ? 11.5 : null,
                          color: colors.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
                ),
                SizedBox(width: compact ? 2 : ThudoSpacing.xs),
                Icon(
                  Icons.open_in_new_rounded,
                  size: compact ? 13 : 14,
                  color: colors.onSurfaceVariant.withValues(alpha: 0.55),
                ),
              ],
            ),
          ),
        ),
      ),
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
    // Research/library info blue
    'ecollection' || 'portal-search' || 'info-news' =>
      isDark ? const Color(0xFF38BDF8) : const Color(0xFF0284C7),
    // Administration slate/teal
    'portal-messages' || 'department-guide' || 'service-hall' || 'phonebook' =>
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
