import 'package:forui/forui.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:thukit/service_hall.dart' as sdk;

import '../../core/core.dart';
import '../../data/campus_clock.dart';
import '../../state/thos_controller.dart';
import '../../state/thukit_thos_controller.dart';
import '../overview/widgets/overview_components.dart' as overview;
import '../services/widgets/service_feature_frame.dart';

class ThosServicesPage extends ConsumerStatefulWidget {
  const ThosServicesPage({
    super.key,
    this.serviceSearch,
    this.webViewOpener,
  });

  /// Optional `package:thukit/service_hall.dart` search & WebView URL adapter.
  final ThuKitServiceHallSearch? serviceSearch;

  /// Override only for deterministic widget tests; production opens
  /// [openAuthenticatedWebView].
  final Future<void> Function(
    BuildContext context, {
    required String title,
    required String url,
    required String subtitle,
  })?
  webViewOpener;

  @override
  ConsumerState<ThosServicesPage> createState() => _ThosServicesPageState();
}

class _ThosServicesPageState extends ConsumerState<ThosServicesPage> {
  final _search = TextEditingController();
  String _query = '';
  bool _onlyOpen = false;
  bool _onlyCollected = false;
  String? _selectedDepartment;
  final Set<String> _togglingCollect = <String>{};
  String? _openingServiceId;
  bool _searchingServer = false;
  List<ThosServiceData>? _serverItems;
  int? _serverReportedTotal;
  String? _serverSearchError;
  int _searchGeneration = 0;

  @override
  void dispose() {
    _searchGeneration++;
    _search.dispose();
    super.dispose();
  }

  Future<ThuKitServiceHallSearch?> _resolveSearch() async {
    if (widget.serviceSearch != null) return widget.serviceSearch;
    try {
      return await ref.read(thuKitServiceHallSearchProvider.future);
    } on Object {
      return null;
    }
  }

  Future<void> _runServerSearch(
    List<ThosServiceData> localCatalog, {
    bool forceRefresh = false,
  }) async {
    final generation = ++_searchGeneration;
    setState(() {
      _searchingServer = true;
      _serverSearchError = null;
    });
    try {
      final search = await _resolveSearch();
      if (!mounted || generation != _searchGeneration) return;
      if (search == null) {
        setState(() {
          _searchingServer = false;
          _serverSearchError = '当前会话未启用服务端检索';
        });
        return;
      }
      final trimmed = _query.trim();
      final selectedDept = _selectedDepartment?.trim();
      final filterMeta = ref.read(thosFilterMetadataProvider).value;
      String? matchedUnitId;
      if (selectedDept != null && selectedDept.isNotEmpty && filterMeta != null) {
        for (final unit in filterMeta.units) {
          if (unit.name.trim() == selectedDept && unit.id.trim().isNotEmpty) {
            matchedUnitId = unit.id.trim();
            break;
          }
        }
      }
      final response = await search.searchServices(
        keyword: trimmed.isEmpty ? null : trimmed,
        unitId: matchedUnitId,
        department: (selectedDept == null || selectedDept.isEmpty)
            ? null
            : selectedDept,
        openOnly: _onlyOpen,
        forceRefresh: forceRefresh,
      );
      if (!mounted || generation != _searchGeneration) return;
      final idByNameDept = <String, String>{
        for (final item in localCatalog)
          '${item.name}\u0000${item.department}': item.id,
      };
      final idByName = <String, String>{
        for (final item in localCatalog) item.name: item.id,
      };
      final mapped = response.data.services
          .map(
            (service) => ThosServiceData(
              id: (service.id != null && service.id!.trim().isNotEmpty)
                  ? service.id!.trim()
                  : idByNameDept['${service.name}\u0000${service.department}'] ??
                        idByName[service.name] ??
                        '',
              name: service.name,
              department: service.department,
              kind: service.kind,
              inOpenPeriod: service.inOpenPeriod,
            ),
          )
          .toList(growable: false);
      setState(() {
        _searchingServer = false;
        _serverItems = mapped;
        _serverReportedTotal = response.data.reportedTotal;
        _serverSearchError = null;
      });
    } on Object catch (error) {
      if (!mounted || generation != _searchGeneration) return;
      setState(() {
        _searchingServer = false;
        _serverSearchError = thosFailureMessage(error);
      });
    }
  }

  void _clearServerSearch() {
    setState(() {
      _searchGeneration++;
      _searchingServer = false;
      _serverItems = null;
      _serverReportedTotal = null;
      _serverSearchError = null;
    });
  }

  Future<void> _toggleCollect(ThosServiceData item, bool currentlyCollected) async {
    if (isSyntheticThosId(item.id) || _togglingCollect.contains(item.id)) return;
    setState(() => _togglingCollect.add(item.id));
    try {
      await ref
          .read(thosCollectedServicesProvider.notifier)
          .setCollected(item.id, !currentlyCollected);
      if (!mounted) return;
      ScaffoldMessenger.maybeOf(context)?.showSnackBar(
        SnackBar(
          content: Text(
            !currentlyCollected ? '已收藏「${item.name}」' : '已取消收藏「${item.name}」',
          ),
        ),
      );
    } on Object catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.maybeOf(context)?.showSnackBar(
        SnackBar(content: Text(thosFailureMessage(error))),
      );
    } finally {
      if (mounted) {
        setState(() => _togglingCollect.remove(item.id));
      }
    }
  }

  Future<void> _openServiceForm(BuildContext context, ThosServiceData item) async {
    if (_openingServiceId != null) return;
    setState(() => _openingServiceId = item.id);
    try {
      if (!isSyntheticThosId(item.id)) {
        try {
          final actions = await ref.read(
            thuKitServiceHallActionsProvider.future,
          );
          final reminder = await actions.serviceReminder(serviceId: item.id);
          if (context.mounted &&
              reminder.enabled &&
              reminder.content.trim().isNotEmpty) {
            final proceed = await showDialog<bool>(
              context: context,
              builder: (dialogContext) => AlertDialog(
                title: Text(
                  reminder.title.trim().isNotEmpty
                      ? reminder.title.trim()
                      : '办理前须知',
                ),
                content: SingleChildScrollView(
                  child: Text(reminder.content.trim()),
                ),
                actions: [
                  TextButton(
                    onPressed: () => Navigator.of(dialogContext).pop(false),
                    child: const Text('取消'),
                  ),
                  FilledButton(
                    onPressed: () => Navigator.of(dialogContext).pop(true),
                    child: const Text('已知晓，继续办理'),
                  ),
                ],
              ),
            );
            if (proceed != true || !context.mounted) return;
          }
        } on Object {
          // Proceed directly when reminder check is unavailable.
        }
      }
      String url;
      if (isSyntheticThosId(item.id)) {
        url = CampusWebViewRegistry.thosDirectHomeUrl;
      } else {
        try {
          final search = await _resolveSearch();
          if (search != null) {
            url = await search.serviceWebViewUrl(item.id);
          } else {
            url = await sdk.ServiceHallClient.serviceWebViewUrl(item.id);
          }
        } on Object {
          url = CampusWebViewRegistry.thosServiceUrl(item.id);
        }
      }
      if (!context.mounted) return;
      final subtitle = item.department.isNotEmpty ? item.department : '在线服务系统';
      if (widget.webViewOpener != null) {
        await widget.webViewOpener!(
          context,
          title: item.name,
          url: url,
          subtitle: subtitle,
        );
        return;
      }
      await openAuthenticatedWebView(
        context,
        title: item.name,
        url: url,
        subtitle: subtitle,
      );
    } finally {
      if (mounted) {
        setState(() => _openingServiceId = null);
      } else {
        _openingServiceId = null;
      }
    }
  }

  Future<void> _refreshAll() {
    ref.invalidate(thosCollectedServicesProvider);
    ref.invalidate(thosFilterMetadataProvider);
    return ref.read(thosServicesProvider.notifier).refresh();
  }

  @override
  Widget build(BuildContext context) {
    final value = ref.watch(thosServicesProvider);
    final servicesData = value.value;
    return ThudoPageScaffold(
      title: const Text('网上服务大厅 · 服务目录'),
      actions: [
        if (servicesData != null)
          Center(
            child: Padding(
              padding: const EdgeInsets.only(right: 4),
              child: ServiceFreshnessPill(
                freshness: ServiceReadFreshness(
                  source: servicesData.source,
                  status: servicesData.complete ? 'ready' : 'stale',
                  generatedAt: parseCampusInstant(servicesData.generatedAt),
                  error: servicesData.error,
                  updating: value.isLoading,
                ),
              ),
            ),
          ),
        ThudoIconButton(
          tooltip: '刷新服务目录',
          onPressed: value.isLoading ? null : _refreshAll,
          icon: const Icon(Icons.refresh),
        ),
      ],
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 1120),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 14, 16, 20),
            child: _body(context, value),
          ),
        ),
      ),
    );
  }

  Widget _body(BuildContext context, AsyncValue<ThosServicesData> value) {
    final cached = value.value;
    if (value.isLoading && cached == null) {
      return const ThudoListSkeleton(itemCount: 6, showLeadingAccent: true);
    }
    if (value.hasError && cached == null) {
      return Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              thosErrorMessage(value.error!),
              style: TextStyle(color: Theme.of(context).colorScheme.error),
            ),
            const SizedBox(height: 12),
            _foruiButton(
              context,
              variant: FButtonVariant.outline,
              size: FButtonSizeVariant.sm,
              onPress: _refreshAll,
              prefix: const Icon(Icons.refresh, size: 16),
              child: const Text('重试'),
            ),
          ],
        ),
      );
    }
    final result = cached ?? value.requireValue;
    final collectedList =
        ref.watch(thosCollectedServicesProvider).value ??
        const <ThosServiceData>[];
    final collectedIds = <String>{for (final c in collectedList) c.id};
    final filterMeta = ref.watch(thosFilterMetadataProvider).value;
    final departments = <String>{
      for (final item in result.items)
        if (item.department.trim().isNotEmpty) item.department.trim(),
      if (filterMeta != null)
        for (final unit in filterMeta.units)
          if (unit.name.trim().isNotEmpty) unit.name.trim(),
    }.toList()..sort();
    final query = _query.trim().toLowerCase();
    final openCount = result.items
        .where((item) => item.inOpenPeriod == true)
        .length;
    final serverItems = _serverItems;
    final baseList = _onlyCollected ? collectedList : (serverItems ?? result.items);
    final items = baseList
        .where((item) {
          if (_onlyOpen && item.inOpenPeriod != true) return false;
          if (_selectedDepartment != null &&
              item.department.trim() != _selectedDepartment) {
            return false;
          }
          if (query.isEmpty) return true;
          return item.name.toLowerCase().contains(query) ||
              item.department.toLowerCase().contains(query);
        })
        .toList(growable: false);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        ThudoFixedProgressSlot(active: value.isLoading || _searchingServer),
        const SizedBox(height: 6),
        Row(
          children: [
            Expanded(
              child: ThudoTextField(
                controller: _search,
                onChanged: (text) => setState(() {
                  _query = text;
                  if (_serverItems != null) {
                    _serverItems = null;
                    _serverReportedTotal = null;
                  }
                }),
                onSubmitted: (_) => _runServerSearch(result.items),
                prefixIcon: const Icon(Icons.search),
                label: const Text('搜索服务名称或部门'),
              ),
            ),
            const SizedBox(width: 8),
            _foruiButton(
              context,
              key: const ValueKey('thos-services-server-search-button'),
              variant: FButtonVariant.secondary,
              size: FButtonSizeVariant.sm,
              onPress: _searchingServer
                  ? null
                  : () => _runServerSearch(result.items),
              prefix: _searchingServer
                  ? const ThudoActivityIndicator(size: 14)
                  : const Icon(Icons.manage_search_rounded, size: 16),
              child: const Text('服务端检索'),
            ),
          ],
        ),
        const SizedBox(height: 10),
        Text(
          _onlyCollected
              ? '我的收藏：${items.length}${items.length != collectedList.length ? ' / 共 ${collectedList.length}' : ''} 项'
              : serverItems != null
              ? '服务端检索结果：${serverItems.length}${_serverReportedTotal != null && _serverReportedTotal! > serverItems.length ? ' / 共 $_serverReportedTotal' : ''} 项'
              : '${result.complete ? result.items.length : '已读取 ${result.items.length}'} 项服务',
          style: Theme.of(context).textTheme.bodySmall?.copyWith(
            fontFeatures: const [FontFeature.tabularFigures()],
          ),
        ),
        const SizedBox(height: 8),
        Wrap(
          spacing: 6,
          runSpacing: 6,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            if (serverItems != null)
              _foruiButton(
                context,
                key: const ValueKey('thos-services-clear-server-search'),
                variant: FButtonVariant.outline,
                size: FButtonSizeVariant.sm,
                onPress: _clearServerSearch,
                child: const Text('恢复目录'),
              ),
            ThudoFilterPill(
              key: const ValueKey('thos-services-only-open-toggle'),
              label: '仅看当前开放办理 ($openCount)',
              selected: _onlyOpen,
              expand: false,
              onPressed: () {
                setState(() => _onlyOpen = !_onlyOpen);
                if (_serverItems != null) {
                  _runServerSearch(result.items);
                }
              },
            ),
            ThudoFilterPill(
              key: const ValueKey('thos-services-only-collected-toggle'),
              label: '我的收藏 (${collectedList.length})',
              selected: _onlyCollected,
              expand: false,
              onPressed: () => setState(() => _onlyCollected = !_onlyCollected),
            ),
            if (departments.isNotEmpty)
              PopupMenuButton<String?>(
                key: const ValueKey('thos-services-unit-filter'),
                tooltip: '按所属机构筛选',
                onSelected: (dept) => setState(() {
                  _selectedDepartment = dept == '' ? null : dept;
                }),
                itemBuilder: (context) => [
                  const PopupMenuItem<String?>(
                    value: '',
                    child: Text('全部机构'),
                  ),
                  for (final dept in departments)
                    PopupMenuItem<String?>(
                      value: dept,
                      child: Text(dept),
                    ),
                ],
                child: AbsorbPointer(
                  child: ThudoFilterPill(
                    label: _selectedDepartment ?? '全部机构',
                    selected: _selectedDepartment != null,
                    expand: false,
                    onPressed: () {},
                  ),
                ),
              ),
          ],
        ),
        if (filterMeta != null && filterMeta.recentSearches.isNotEmpty) ...[
          const SizedBox(height: 6),
          Wrap(
            spacing: 6,
            runSpacing: 4,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Text(
                '最近搜索：',
                style: Theme.of(context).textTheme.labelSmall,
              ),
              for (final term in filterMeta.recentSearches.take(6))
                ThudoFilterPill(
                  label: term,
                  selected: _query.trim() == term,
                  expand: false,
                  onPressed: () {
                    _search.text = term;
                    setState(() => _query = term);
                    _runServerSearch(result.items);
                  },
                ),
            ],
          ),
        ],
        if (_serverSearchError != null) ...[
          const SizedBox(height: 8),
          Text(
            _serverSearchError!,
            style: TextStyle(color: Theme.of(context).colorScheme.error),
          ),
        ],
        if (result.error != null) ...[
          const SizedBox(height: 8),
          Text(
            result.error!,
            style: TextStyle(color: Theme.of(context).colorScheme.error),
          ),
        ],
        const SizedBox(height: 10),
        Expanded(
          child: RefreshIndicator(
            onRefresh: _refreshAll,
            child: items.isEmpty
                ? LayoutBuilder(
                    builder: (context, constraints) => SingleChildScrollView(
                      physics: const AlwaysScrollableScrollPhysics(),
                      child: SizedBox(
                        height: constraints.maxHeight,
                        child: Center(
                          child: Text(
                            result.items.isEmpty && result.complete
                                ? '服务目录暂无项目'
                                : '没有匹配的服务',
                          ),
                        ),
                      ),
                    ),
                  )
                : SingleChildScrollView(
                    physics: const AlwaysScrollableScrollPhysics(),
                    child: ThudoCardGrid(
                      minCardWidth: 300,
                      maxColumns: 3,
                      gap: 10,
                      equalHeights: true,
                      perRowHeights: true,
                      children: [
                        for (final item in items)
                          _ServiceRow(
                            item: item,
                            canCollect: !isSyntheticThosId(item.id),
                            isCollected: collectedIds.contains(item.id),
                            collectBusy: _togglingCollect.contains(item.id),
                            onToggleCollect: () => _toggleCollect(
                              item,
                              collectedIds.contains(item.id),
                            ),
                            onOpen: _openingServiceId != null
                                ? null
                                : () => _openServiceForm(context, item),
                          ),
                      ],
                    ),
                  ),
          ),
        ),
      ],
    );
  }
}

class _ServiceRow extends StatelessWidget {
  const _ServiceRow({
    required this.item,
    required this.onOpen,
    this.canCollect = false,
    this.isCollected = false,
    this.collectBusy = false,
    this.onToggleCollect,
  });

  final ThosServiceData item;
  final VoidCallback? onOpen;
  final bool canCollect;
  final bool isCollected;
  final bool collectBusy;
  final VoidCallback? onToggleCollect;

  String _kindLabel(String? kind) => switch ((kind ?? '').trim().toLowerCase()) {
    'form' => '在线表单',
    'guide' => '办事指南',
    'integration' => '综合服务',
    'group' => '服务组',
    final other => other,
  };

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final tokens = ThudoThemeExtension.of(context);
    final isOpen = item.inOpenPeriod;
    final statusColor = isOpen == true
        ? tokens.success
        : isOpen == false
        ? tokens.warning
        : scheme.primary;
    final kindLabel = _kindLabel(item.kind);

    return overview.ThudoSurface(
      padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 10),
      radius: 14,
      leadingAccentColor: statusColor,
      leadingAccentWidth: 2.5,
      child: Row(
        children: [
          Container(
            width: 34,
            height: 34,
            decoration: BoxDecoration(
              color: statusColor.withValues(alpha: 0.13),
              borderRadius: BorderRadius.circular(9),
              border: Border.all(color: statusColor.withValues(alpha: 0.25)),
            ),
            child: Icon(
              Icons.description_outlined,
              size: 18,
              color: statusColor,
            ),
          ),
          const SizedBox(width: 11),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  item.name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.titleSmall?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 4),
                Wrap(
                  spacing: 6,
                  runSpacing: 4,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    if (isOpen == true)
                      const ThudoStatusPill(
                        label: '开放办理',
                        tone: ThudoStatusTone.success,
                        compact: true,
                      )
                    else if (isOpen == false)
                      const ThudoStatusPill(
                        label: '非开放时段',
                        tone: ThudoStatusTone.warning,
                        compact: true,
                      ),
                    if (item.department.isNotEmpty)
                      ThudoStatusPill(
                        icon: Icons.apartment_outlined,
                        label: item.department,
                        tone: ThudoStatusTone.neutral,
                        compact: true,
                      ),
                    if (kindLabel.isNotEmpty)
                      ThudoStatusPill(
                        label: kindLabel,
                        tone: ThudoStatusTone.info,
                        compact: true,
                      ),
                  ],
                ),
              ],
            ),
          ),
          if (canCollect) ...[
            const SizedBox(width: 4),
            IconButton(
              key: ValueKey('thos-service-collect-${item.id}'),
              tooltip: isCollected ? '取消收藏' : '收藏服务',
              onPressed: collectBusy ? null : onToggleCollect,
              icon: collectBusy
                  ? const SizedBox(
                      width: 16,
                      height: 16,
                      child: ThudoActivityIndicator(size: 14),
                    )
                  : Icon(
                      isCollected
                          ? Icons.star_rounded
                          : Icons.star_outline_rounded,
                      size: 20,
                      color: isCollected
                          ? tokens.warning
                          : scheme.onSurfaceVariant,
                    ),
            ),
          ],
          const SizedBox(width: 4),
          _foruiButton(
            context,
            variant: FButtonVariant.secondary,
            size: FButtonSizeVariant.sm,
            onPress: onOpen,
            prefix: const Icon(Icons.open_in_new_rounded, size: 15),
            child: const Text('办理'),
          ),
        ],
      ),
    );
  }
}


Widget _foruiButton(
  BuildContext context, {
  Key? key,
  required FButtonVariant variant,
  FButtonSizeVariant size = FButtonSizeVariant.sm,
  required VoidCallback? onPress,
  Widget? prefix,
  required Widget child,
}) {
  final button = FButton(
    key: key,
    variant: variant,
    size: size,
    mainAxisSize: MainAxisSize.min,
    onPress: onPress,
    prefix: prefix,
    child: child,
  );
  if (hasForuiTheme(context)) return button;
  final isDark = Theme.of(context).brightness == Brightness.dark;
  return FTheme(
    data: isDark ? FTheme.neutral.dark.touch : FTheme.neutral.light.touch,
    child: button,
  );
}
