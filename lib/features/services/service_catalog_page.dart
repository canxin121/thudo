import 'dart:async';

import 'package:flutter/material.dart';
import 'package:forui/forui.dart';

import 'package:thudo/core/core.dart';
import 'package:thudo/data/service_catalog_repository.dart';

import 'package:thudo/features/academic_extra/academic_extra_page.dart';
import 'package:thudo/features/campus_life_extra/campus_life_extra_page.dart';
import 'package:thudo/features/finance/finance_page.dart';
import 'package:thudo/features/sports/sports_page.dart';

import 'extra_campus_services_page.dart';
import 'service_models.dart';
import 'widgets/extra_services_glance_card.dart';
import 'widgets/service_card.dart';
import 'widgets/service_category_filter.dart';
import 'widgets/service_state_views.dart';

class ServiceCatalogPage extends StatefulWidget {
  const ServiceCatalogPage({
    super.key,
    this.state = const ServiceCatalogState.error('服务目录未配置，无法确认可用能力'),
    this.repository,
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
  });

  final ServiceCatalogState state;
  final ServiceCatalogRepository? repository;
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

  @override
  State<ServiceCatalogPage> createState() => _ServiceCatalogPageState();
}

class _ServiceCatalogPageState extends State<ServiceCatalogPage> {
  late ServiceCategory? _selectedCategory = widget.initialCategory;
  late ServiceCatalogState _repositoryState = widget.state;
  var _loadGeneration = 0;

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

  @override
  Widget build(BuildContext context) {
    final backendState = _state;
    final state =
        backendState is ServiceCatalogReadyState &&
            backendState.services.isNotEmpty &&
            widget.onOpenLaundry != null
        ? ServiceCatalogState.ready([
            ...backendState.services.where(
              (service) => service.id != 'laundry',
            ),
            laundryServiceItem,
          ])
        : backendState;
    final categories = _categoriesFor(state);
    final selectedCategory = categories.contains(_selectedCategory)
        ? _selectedCategory
        : null;

    return Scaffold(
      body: SafeArea(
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
                if (categories.isNotEmpty) ...[
                  const SizedBox(height: ThudoSpacing.xl),
                  ServiceCategoryFilter(
                    categories: categories,
                    selectedCategory: selectedCategory,
                    onChanged: _selectCategory,
                  ),
                ],
                const SizedBox(height: ThudoSpacing.xl),
                _CatalogStateContent(
                  state: state,
                  selectedCategory: selectedCategory,
                  onRetry: _retryCallback,
                  onServiceTap: (service) {
                    if (service.id == 'laundry') {
                      widget.onOpenLaundry?.call();
                    } else {
                      widget.onServiceTap?.call(service);
                    }
                  },
                  previewBuilder: widget.previewBuilder,
                  emptyTitle: widget.emptyTitle,
                  emptyMessage: widget.emptyMessage,
                  filteredEmptyTitle: widget.filteredEmptyTitle,
                  filteredEmptyMessage: widget.filteredEmptyMessage,
                ),
                const SizedBox(height: ThudoSpacing.lg),
                ExtraServicesGlanceCard(
                  onTap: () {
                    Navigator.of(context).push<void>(
                      MaterialPageRoute<void>(
                        builder: (_) => const ExtraCampusServicesPage(),
                      ),
                    );
                  },
                ),
                const SizedBox(height: ThudoSpacing.md),
                ThudoCardGrid(
                  children: [
                    _QuickModuleCard(
                      icon: Icons.sports_tennis_rounded,
                      title: '体育场馆预约',
                      subtitle: '场馆余量查询 · 验证码下单 · 我的预约',
                      onTap: () {
                        Navigator.of(context).push<void>(
                          MaterialPageRoute<void>(
                            builder: (_) => const SportsPage(),
                          ),
                        );
                      },
                    ),
                    _QuickModuleCard(
                      icon: Icons.account_balance_wallet_rounded,
                      title: '财务与补助',
                      subtitle: '研究生补助 · 银行缴费流水 · 电子发票',
                      onTap: () {
                        Navigator.of(context).push<void>(
                          MaterialPageRoute<void>(
                            builder: (_) => const FinancePage(),
                          ),
                        );
                      },
                    ),
                    _QuickModuleCard(
                      icon: Icons.school_rounded,
                      title: '学业拓展',
                      subtitle: '培养方案 · 体测成绩 · 课程评教 · 课程成绩',
                      onTap: () {
                        Navigator.of(context).push<void>(
                          MaterialPageRoute<void>(
                            builder: (_) => const AcademicExtraPage(),
                          ),
                        );
                      },
                    ),
                    _QuickModuleCard(
                      icon: Icons.local_library_rounded,
                      title: '教参与生活拓展',
                      subtitle: '教参检索 · 图书馆研讨间 · 宿舍订水',
                      onTap: () {
                        Navigator.of(context).push<void>(
                          MaterialPageRoute<void>(
                            builder: (_) => const CampusLifeExtraPage(),
                          ),
                        );
                      },
                    ),
                  ],
                ),
                if (widget.onOpenLaundry != null &&
                    (backendState is! ServiceCatalogReadyState ||
                        backendState.services.isEmpty)) ...[
                  const SizedBox(height: ThudoSpacing.xl),
                  ThudoCardGrid(
                    children: [
                      ServiceCard(
                        service: laundryServiceItem,
                        onTap: widget.onOpenLaundry,
                        preview: widget.previewBuilder?.call(
                          context,
                          laundryServiceItem,
                        ),
                      ),
                    ],
                  ),
                ],
              ],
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

  List<ServiceCategory> _categoriesFor(ServiceCatalogState state) {
    final supplied = widget.availableCategories;
    if (supplied != null) {
      return _uniqueCategories(supplied);
    }
    if (state is! ServiceCatalogReadyState) {
      return const [];
    }

    final present = state.services.map((service) => service.category).toSet();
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
          FButton.icon(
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

class _CatalogStateContent extends StatelessWidget {
  const _CatalogStateContent({
    required this.state,
    required this.selectedCategory,
    required this.onRetry,
    required this.onServiceTap,
    required this.previewBuilder,
    required this.emptyTitle,
    required this.emptyMessage,
    required this.filteredEmptyTitle,
    required this.filteredEmptyMessage,
  });

  final ServiceCatalogState state;
  final ServiceCategory? selectedCategory;
  final VoidCallback? onRetry;
  final ValueChanged<ServiceItem>? onServiceTap;
  final Widget? Function(BuildContext, ServiceItem)? previewBuilder;
  final String emptyTitle;
  final String emptyMessage;
  final String filteredEmptyTitle;
  final String filteredEmptyMessage;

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

    final ready = state as ServiceCatalogReadyState;
    final services = selectedCategory == null
        ? ready.services
        : ready.services
              .where((service) => service.category == selectedCategory)
              .toList(growable: false);
    if (services.isEmpty) {
      final filtered = selectedCategory != null;
      if (!filtered) {
        return _StateSurface(
          child: ServiceErrorState(
            title: '服务目录未确认',
            message: '暂时无法确认可用服务，请刷新后重试',
            onRetry: onRetry,
          ),
        );
      }
      return _StateSurface(
        child: ServiceEmptyState(
          title: filtered ? filteredEmptyTitle : emptyTitle,
          message: filtered ? filteredEmptyMessage : emptyMessage,
        ),
      );
    }

    return _ServiceGrid(
      services: services,
      onServiceTap: onServiceTap,
      previewBuilder: previewBuilder,
    );
  }
}

class _ServiceGrid extends StatelessWidget {
  const _ServiceGrid({
    required this.services,
    required this.onServiceTap,
    required this.previewBuilder,
  });

  final List<ServiceItem> services;
  final ValueChanged<ServiceItem>? onServiceTap;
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
            onTap: onServiceTap == null ? null : () => onServiceTap!(service),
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

class _QuickModuleCard extends StatelessWidget {
  const _QuickModuleCard({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.onTap,
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    return ThudoSurface(
      padding: EdgeInsets.zero,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(18),
        child: Padding(
          padding: const EdgeInsets.all(ThudoSpacing.lg),
          child: Row(
            children: [
              Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(
                  color: colors.primaryContainer,
                  borderRadius: BorderRadius.circular(12),
                ),
                alignment: Alignment.center,
                child: Icon(icon, size: 20, color: colors.onPrimaryContainer),
              ),
              const SizedBox(width: ThudoSpacing.md),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      title,
                      style: theme.textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      subtitle,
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
                size: 20,
                color: colors.onSurfaceVariant,
              ),
            ],
          ),
        ),
      ),
    );
  }
}
