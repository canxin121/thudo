import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:forui/forui.dart';
import 'package:material_ui/material_ui.dart';
import 'package:thukit/public_campus.dart';
import 'package:thukit/webview.dart';

import '../../core/core.dart' hide ThudoColors;
import '../../data/thukit_failure.dart';
import '../../state/thukit_client_provider.dart';
import '../overview/overview_theme.dart';

const String _hospitalRegistrationFlowKey = 'hospital_registration';
const String _hospitalReimbursementFlowKey = 'hospital_reimbursement';
const String _fallbackHospitalWebUrl = 'https://hospital.tsinghua.edu.cn/';

const List<String> _quickMedicineKeywords = <String>[
  '布洛芬',
  '阿莫西林',
  '板蓝根',
  '连花清瘟',
];

typedef HospitalMedicineSearchLoader =
    Future<List<HospitalMedicineItem>> Function({
      required String query,
      required HospitalMedicineCategory category,
      int page,
    });

typedef HospitalWebViewUrlResolver = Future<String?> Function(String flowKey);

typedef HospitalWebViewOpener =
    Future<void> Function(
      BuildContext context, {
      required String title,
      required String url,
      String? subtitle,
    });

extension _HospitalMedicineCategoryLabel on HospitalMedicineCategory {
  String get label => switch (this) {
    HospitalMedicineCategory.westernMedicine => '西成药',
    HospitalMedicineCategory.chinesePatentMedicine => '中成药',
    HospitalMedicineCategory.chineseHerbalMedicine => '中草药',
  };
}

/// Tsinghua University Hospital Medicine Query page (校医院药品查询).
class HospitalMedicinePage extends ConsumerStatefulWidget {
  const HospitalMedicinePage({
    super.key,
    this.searchMedicines,
    this.resolveWebViewUrl,
    this.onOpenWebView,
  });

  final HospitalMedicineSearchLoader? searchMedicines;
  final HospitalWebViewUrlResolver? resolveWebViewUrl;
  final HospitalWebViewOpener? onOpenWebView;

  @override
  ConsumerState<HospitalMedicinePage> createState() =>
      _HospitalMedicinePageState();
}

class _HospitalMedicinePageState extends ConsumerState<HospitalMedicinePage> {
  final TextEditingController _searchController = TextEditingController();
  final ScrollController _scrollController = ScrollController();

  HospitalMedicineCategory _selectedCategory =
      HospitalMedicineCategory.westernMedicine;
  String _activeQuery = '';
  int _currentPage = 1;
  bool _hasMore = false;
  bool _loading = false;
  bool _loadingMore = false;
  bool _hasSearched = false;
  String? _errorMessage;
  int _requestGeneration = 0;

  List<HospitalMedicineItem> _items = const <HospitalMedicineItem>[];

  @override
  void initState() {
    super.initState();
    _scrollController.addListener(_handleScroll);
  }

  @override
  void dispose() {
    _scrollController.removeListener(_handleScroll);
    _scrollController.dispose();
    _searchController.dispose();
    super.dispose();
  }

  void _handleScroll() {
    if (!_hasSearched || !_hasMore || _loading || _loadingMore) return;
    if (!_scrollController.hasClients) return;
    final position = _scrollController.position;
    if (position.maxScrollExtent <= 0) return;
    if (position.pixels >= position.maxScrollExtent - 180) {
      unawaited(_runSearch(reset: false));
    }
  }

  Future<List<HospitalMedicineItem>> _callSearchMedicines({
    required String query,
    required HospitalMedicineCategory category,
    required int page,
  }) async {
    final loader = widget.searchMedicines;
    if (loader != null) {
      return loader(query: query, category: category, page: page);
    }
    final client = await ref.read(thuKitClientProvider.future);
    return ThuKitFailure.guard(
      () => client.publicCampus.hospitalSearchMedicines(
        query: query,
        category: category,
        page: page,
      ),
    );
  }

  Future<void> _runSearch({required bool reset}) async {
    final query = reset ? _searchController.text.trim() : _activeQuery;
    if (query.isEmpty) {
      setState(() {
        _activeQuery = '';
        _hasSearched = false;
        _items = const <HospitalMedicineItem>[];
        _hasMore = false;
        _errorMessage = null;
      });
      return;
    }

    if (!reset && (_loading || _loadingMore || !_hasMore)) {
      return;
    }

    final generation = ++_requestGeneration;
    final targetPage = reset ? 1 : _currentPage + 1;

    setState(() {
      _activeQuery = query;
      _hasSearched = true;
      if (reset) {
        _loading = true;
        _loadingMore = false;
        _errorMessage = null;
      } else {
        _loadingMore = true;
      }
    });

    try {
      final incoming = await _callSearchMedicines(
        query: query,
        category: _selectedCategory,
        page: targetPage,
      );
      if (!mounted || generation != _requestGeneration) return;

      setState(() {
        _currentPage = targetPage;
        if (reset) {
          _items = incoming;
          _hasMore = incoming.isNotEmpty;
        } else {
          final existingIds = _items.map((item) => item.xmid).toSet();
          final merged = <HospitalMedicineItem>[..._items];
          var addedCount = 0;
          for (final item in incoming) {
            if (item.xmid.isEmpty || existingIds.add(item.xmid)) {
              merged.add(item);
              addedCount++;
            }
          }
          _items = merged;
          _hasMore = incoming.isNotEmpty && addedCount > 0;
        }
        _loading = false;
        _loadingMore = false;
        _errorMessage = null;
      });
    } catch (error) {
      if (!mounted || generation != _requestGeneration) return;
      final message = '查询药品失败：${thuKitErrorMessage(error)}';
      setState(() {
        _loading = false;
        _loadingMore = false;
        if (reset) {
          _errorMessage = message;
        }
      });
      if (!reset) {
        showThudoToast(context, message, isError: true);
      }
    }
  }

  void _selectCategory(HospitalMedicineCategory category) {
    if (_selectedCategory == category) return;
    setState(() {
      _selectedCategory = category;
    });
    if (_activeQuery.isNotEmpty) {
      unawaited(_runSearch(reset: true));
    }
  }

  void _clearSearch() {
    _searchController.clear();
    _requestGeneration++;
    setState(() {
      _activeQuery = '';
      _hasSearched = false;
      _items = const <HospitalMedicineItem>[];
      _currentPage = 1;
      _hasMore = false;
      _loading = false;
      _loadingMore = false;
      _errorMessage = null;
    });
  }

  void _applyQuickKeyword(String keyword) {
    _searchController.text = keyword;
    unawaited(_runSearch(reset: true));
  }

  Future<void> _openHospitalFlow({
    required String flowKey,
    required String title,
    required String subtitle,
  }) async {
    String? resolvedUrl;
    try {
      final resolver = widget.resolveWebViewUrl;
      resolvedUrl = resolver != null
          ? await resolver(flowKey)
          : await ThuKitFailure.guard(
              () => CampusWebViewCatalog.urlFor(flowKey),
            );
    } catch (_) {
      resolvedUrl = null;
    }

    final targetUrl = (resolvedUrl?.trim().isNotEmpty ?? false)
        ? resolvedUrl!.trim()
        : _fallbackHospitalWebUrl;

    if (!mounted) return;
    final opener = widget.onOpenWebView;
    if (opener != null) {
      await opener(context, title: title, url: targetUrl, subtitle: subtitle);
    } else {
      await openAuthenticatedWebView(
        context,
        title: title,
        url: targetUrl,
        subtitle: subtitle,
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = ThudoColors.of(context);

    return ThudoPageScaffold(
      title: const Text('校医院药品查询'),
      actions: [
        _buildHospitalServicesMenu(context, colors),
        ThudoIconButton(
          tooltip: '刷新查询',
          onPressed: (_loading || _activeQuery.isEmpty)
              ? null
              : () => _runSearch(reset: true),
          icon: const Icon(Icons.refresh_rounded),
        ),
      ],
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 1440),
          child: RefreshIndicator(
            onRefresh: () async {
              if (_activeQuery.isNotEmpty) {
                await _runSearch(reset: true);
              }
            },
            child: ListView(
              physics: const AlwaysScrollableScrollPhysics(),
              controller: _scrollController,
              padding: const EdgeInsets.fromLTRB(16, 10, 16, 24),
              children: [
                ThudoFixedProgressSlot(
                  active: _loading && _items.isNotEmpty,
                ),
                const SizedBox(height: 4),
                _buildSearchAndCategoryCard(context, colors),
                const SizedBox(height: 10),
                _buildResultsArea(context, colors),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildHospitalServicesMenu(
    BuildContext context,
    OverviewColors colors,
  ) {
    final textTheme = Theme.of(context).textTheme;
    return Material(
      type: MaterialType.transparency,
      child: PopupMenuButton<String>(
        key: const Key('hospital_services_menu_button'),
        tooltip: '校医院服务',
        onSelected: (flowKey) {
          if (flowKey == _hospitalRegistrationFlowKey) {
            unawaited(
              _openHospitalFlow(
                flowKey: _hospitalRegistrationFlowKey,
                title: '校医院挂号预约',
                subtitle: '校医院官方服务网页版',
              ),
            );
          } else if (flowKey == _hospitalReimbursementFlowKey) {
            unawaited(
              _openHospitalFlow(
                flowKey: _hospitalReimbursementFlowKey,
                title: '公费医疗报销',
                subtitle: '校医院公费医疗报销网页版',
              ),
            );
          }
        },
        itemBuilder: (context) => const [
          PopupMenuItem<String>(
            key: Key('hospital_action_registration'),
            value: _hospitalRegistrationFlowKey,
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(Icons.medical_services_outlined, size: 18),
                SizedBox(width: 8),
                Text('校医院挂号预约'),
              ],
            ),
          ),
          PopupMenuItem<String>(
            key: Key('hospital_action_reimbursement'),
            value: _hospitalReimbursementFlowKey,
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(Icons.receipt_long_outlined, size: 18),
                SizedBox(width: 8),
                Text('公费医疗报销'),
              ],
            ),
          ),
        ],
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
          decoration: BoxDecoration(
            color: colors.surfaceSubtle,
            borderRadius: BorderRadius.circular(8),
            border: Border.all(color: colors.border),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(Icons.local_hospital_outlined, size: 15, color: colors.ink),
              const SizedBox(width: 5),
              Text(
                '校医院服务',
                style: textTheme.labelMedium?.copyWith(
                  color: colors.ink,
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(width: 2),
              Icon(Icons.arrow_drop_down_rounded, size: 16, color: colors.muted),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildSearchAndCategoryCard(
    BuildContext context,
    OverviewColors colors,
  ) {
    final theme = Theme.of(context);
    return ThudoSurface(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          LayoutBuilder(
            builder: (context, constraints) {
              final isWide = constraints.maxWidth >= 720;
              final searchField = ThudoTextField(
                key: const Key('hospital_medicine_search_field'),
                controller: _searchController,
                hint: '输入药品名称关键词（如：布洛芬、板蓝根）',
                textInputAction: TextInputAction.search,
                onSubmitted: (_) => _runSearch(reset: true),
                onChanged: (_) => setState(() {}),
                prefixIcon: const Icon(Icons.search_rounded, size: 18),
                suffixIcon: _searchController.text.isEmpty
                    ? null
                    : ThudoIconButton(
                        tooltip: '清空搜索',
                        onPressed: _clearSearch,
                        icon: const Icon(Icons.close_rounded, size: 16),
                      ),
              );
              final searchButton = ThudoButton(
                key: const Key('hospital_medicine_search_button'),
                variant: FButtonVariant.primary,
                size: FButtonSizeVariant.sm,
                mainAxisSize: MainAxisSize.min,
                onPress: () => _runSearch(reset: true),
                prefix: const Icon(Icons.search_rounded, size: 15),
                child: const Text('查询'),
              );
              final categoryPills = Wrap(
                crossAxisAlignment: WrapCrossAlignment.center,
                spacing: 6,
                runSpacing: 6,
                children: [
                  for (final category in HospitalMedicineCategory.values)
                    ThudoFilterPill(
                      key: ValueKey<String>(
                        'hospital_category_${category.wireValue}',
                      ),
                      label: category.label,
                      selected: _selectedCategory == category,
                      expand: false,
                      onPressed: () => _selectCategory(category),
                    ),
                ],
              );
              if (isWide) {
                return Row(
                  crossAxisAlignment: CrossAxisAlignment.center,
                  children: [
                    ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 380),
                      child: searchField,
                    ),
                    const SizedBox(width: 8),
                    searchButton,
                    const SizedBox(width: 12),
                    Expanded(
                      child: Align(
                        alignment: Alignment.centerRight,
                        child: categoryPills,
                      ),
                    ),
                  ],
                );
              }
              return Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      Expanded(child: searchField),
                      const SizedBox(width: 8),
                      searchButton,
                    ],
                  ),
                  const SizedBox(height: 8),
                  categoryPills,
                ],
              );
            },
          ),
          if (!_hasSearched) ...[
            const SizedBox(height: 8),
            Row(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                Text(
                  '常用查询：',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: colors.muted,
                  ),
                ),
                const SizedBox(width: 6),
                Expanded(
                  child: Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    children: [
                      for (final kw in _quickMedicineKeywords)
                        Material(
                          color: colors.surfaceSubtle,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(999),
                            side: BorderSide(
                              color: colors.border.withValues(alpha: 0.40),
                              width: 0.75,
                            ),
                          ),
                          clipBehavior: Clip.antiAlias,
                          child: InkWell(
                            onTap: () => _applyQuickKeyword(kw),
                            child: Padding(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 10,
                                vertical: 5,
                              ),
                              child: Text(
                                kw,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                textAlign: TextAlign.center,
                                style: theme.textTheme.labelSmall?.copyWith(
                                  color: colors.ink,
                                  fontWeight: FontWeight.w500,
                                ),
                              ),
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
              ],
            ),
          ] else if (!_loading) ...[
            const SizedBox(height: 7),
            Row(
              children: [
                Icon(Icons.medication_outlined, size: 15, color: colors.muted),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    '“$_activeQuery” · ${_selectedCategory.label}（已加载 ${_items.length} 条，第 $_currentPage 页）',
                    style: Theme.of(
                      context,
                    ).textTheme.bodySmall?.copyWith(color: colors.muted),
                  ),
                ),
                ThudoButton(
                  variant: FButtonVariant.ghost,
                  size: FButtonSizeVariant.xs,
                  onPress: _clearSearch,
                  child: const Text('清空'),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildResultsArea(BuildContext context, OverviewColors colors) {
    if (_loading && _items.isEmpty) {
      return const ThudoListSkeleton(itemCount: 5, showLeadingAccent: true);
    }
    if (_errorMessage != null && _items.isEmpty) {
      return ThudoSurface(
        padding: const EdgeInsets.all(22),
        child: Column(
          children: [
            const Icon(Icons.cloud_off_outlined, size: 30),
            const SizedBox(height: 8),
            Text(_errorMessage!, textAlign: TextAlign.center),
            const SizedBox(height: 14),
            ThudoButton(
              variant: FButtonVariant.primary,
              size: FButtonSizeVariant.sm,
              onPress: () => _runSearch(reset: true),
              prefix: const Icon(Icons.refresh_rounded, size: 16),
              child: const Text('重试'),
            ),
          ],
        ),
      );
    }
    if (!_hasSearched) {
      return const _HospitalStatusCard(
        icon: Icons.local_pharmacy_outlined,
        title: '搜索校医院药品目录',
        subtitle: '支持按西成药、中成药、中草药分类查询药品规格、产地与参考单价',
      );
    }
    if (_items.isEmpty) {
      return _HospitalStatusCard(
        icon: Icons.search_off_rounded,
        title: '未在「${_selectedCategory.label}」中找到“$_activeQuery”',
        subtitle: '可尝试切换其他药品分类或更换关键词',
      );
    }

    return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (final item in _items) ...[
            _MedicineItemCard(item: item, colors: colors),
            const SizedBox(height: 8),
          ],
          const SizedBox(height: 4),
          if (_hasMore)
            Center(
              child: ThudoButton(
                key: const Key('hospital_medicine_load_more'),
                variant: FButtonVariant.outline,
                size: FButtonSizeVariant.sm,
                mainAxisSize: MainAxisSize.min,
                loading: _loadingMore,
                loadingLabel: '正在加载更多…',
                onPress: _loadingMore ? null : () => _runSearch(reset: false),
                prefix: const Icon(Icons.expand_more_rounded, size: 18),
                child: const Text('加载更多'),
              ),
            )
          else
            Center(
              child: Text(
                '已显示全部查询结果',
                style: Theme.of(
                  context,
                ).textTheme.bodySmall?.copyWith(color: colors.muted),
              ),
            ),
        ],
      );
  }
}

class _MedicineItemCard extends StatelessWidget {
  const _MedicineItemCard({required this.item, required this.colors});

  final HospitalMedicineItem item;
  final OverviewColors colors;

  String? get _formattedPrice {
    final raw = item.dj?.trim() ?? '';
    if (raw.isEmpty) return null;
    if (raw.startsWith('¥') || raw.startsWith('￥')) return raw;
    return '¥$raw';
  }

  ({IconData icon, Color fg, Color bg}) _categoryStyle(
    BuildContext context,
    String category,
  ) {
    final tokens = ThudoThemeExtension.of(context);
    if (category.contains('中草药')) {
      return (
        icon: Icons.spa_outlined,
        fg: colors.amber,
        bg: colors.amberSoft,
      );
    }
    if (category.contains('中成药')) {
      return (
        icon: Icons.eco_outlined,
        fg: tokens.success,
        bg: tokens.success.withValues(alpha: 0.12),
      );
    }
    if (category.contains('西')) {
      return (
        icon: Icons.medication_outlined,
        fg: colors.primary,
        bg: colors.primarySoft,
      );
    }
    return (
      icon: Icons.local_pharmacy_outlined,
      fg: colors.violet,
      bg: colors.violetSoft,
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final spec = item.gg?.trim() ?? '';
    final origin = item.cd?.trim() ?? '';
    final unit = item.dw?.trim() ?? '';
    final category = item.sflbmc.trim();
    final price = _formattedPrice;
    final catStyle = _categoryStyle(context, category);

    return ThudoSurface(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 32,
            height: 32,
            decoration: BoxDecoration(
              color: catStyle.bg,
              borderRadius: BorderRadius.circular(8),
              border: Border.all(
                color: catStyle.fg.withValues(alpha: 0.22),
                width: 0.8,
              ),
            ),
            alignment: Alignment.center,
            child: Icon(catStyle.icon, size: 17, color: catStyle.fg),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            item.xmmc,
                            style: theme.textTheme.titleSmall?.copyWith(
                              fontWeight: FontWeight.w700,
                              color: colors.ink,
                            ),
                          ),
                          if (category.isNotEmpty || unit.isNotEmpty) ...[
                            const SizedBox(height: 4),
                            Wrap(
                              crossAxisAlignment: WrapCrossAlignment.center,
                              spacing: 6,
                              runSpacing: 4,
                              children: [
                                if (category.isNotEmpty)
                                  ThudoStatusPill(
                                    label: category,
                                    customColor: catStyle.fg,
                                    compact: true,
                                  ),
                                if (unit.isNotEmpty)
                                  ThudoStatusPill(
                                    label: '单位：$unit',
                                    tone: ThudoStatusTone.neutral,
                                    compact: true,
                                  ),
                              ],
                            ),
                          ],
                        ],
                      ),
                    ),
                    if (price != null) ...[
                      const SizedBox(width: 10),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 9,
                          vertical: 4,
                        ),
                        decoration: BoxDecoration(
                          color: colors.primarySoft,
                          borderRadius: BorderRadius.circular(999),
                          border: Border.all(
                            color: colors.primary.withValues(alpha: 0.22),
                            width: 0.8,
                          ),
                        ),
                        child: Text(
                          unit.isNotEmpty ? '$price / $unit' : price,
                          style: theme.textTheme.labelMedium?.copyWith(
                            color: colors.primary,
                            fontWeight: FontWeight.w700,
                            fontFamily: 'monospace',
                            fontFeatures: const [FontFeature.tabularFigures()],
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
                if (spec.isNotEmpty || origin.isNotEmpty) ...[
                  const SizedBox(height: 7),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 9,
                      vertical: 6,
                    ),
                    decoration: BoxDecoration(
                      color: colors.surfaceSubtle,
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        if (spec.isNotEmpty)
                          Expanded(
                            child: _MedicineMetaColumn(
                              icon: Icons.straighten_outlined,
                              label: unit.isNotEmpty ? '规格 · $unit' : '规格',
                              value: '规格：$spec',
                              colors: colors,
                            ),
                          ),
                        if (spec.isNotEmpty && origin.isNotEmpty)
                          Container(
                            width: 1,
                            height: 24,
                            margin: const EdgeInsets.symmetric(horizontal: 8),
                            color: colors.border,
                          ),
                        if (origin.isNotEmpty)
                          Expanded(
                            child: _MedicineMetaColumn(
                              icon: Icons.factory_outlined,
                              label: '产地',
                              value: '产地：$origin',
                              colors: colors,
                            ),
                          ),
                      ],
                    ),
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _MedicineMetaColumn extends StatelessWidget {
  const _MedicineMetaColumn({
    required this.icon,
    required this.label,
    required this.value,
    required this.colors,
  });

  final IconData icon;
  final String label;
  final String value;
  final OverviewColors colors;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 12, color: colors.muted),
            const SizedBox(width: 4),
            Text(
              label,
              style: theme.textTheme.labelSmall?.copyWith(
                color: colors.muted,
                fontSize: 10,
              ),
            ),
          ],
        ),
        const SizedBox(height: 2),
        Text(
          value,
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
          style: theme.textTheme.bodySmall?.copyWith(
            color: colors.ink,
            fontWeight: FontWeight.w500,
          ),
        ),
      ],
    );
  }
}

class _HospitalStatusCard extends StatelessWidget {
  const _HospitalStatusCard({
    required this.icon,
    required this.title,
    this.subtitle,
  });

  final IconData icon;
  final String title;
  final String? subtitle;

  @override
  Widget build(BuildContext context) {
    final colors = ThudoColors.of(context);
    return ThudoSurface(
      padding: const EdgeInsets.all(24),
      child: Column(
        children: [
          Icon(icon, size: 30, color: colors.muted),
          const SizedBox(height: 10),
          Text(
            title,
            style: Theme.of(context).textTheme.titleMedium,
            textAlign: TextAlign.center,
          ),
          if (subtitle != null) ...[
            const SizedBox(height: 6),
            Text(
              subtitle!,
              style: Theme.of(
                context,
              ).textTheme.bodySmall?.copyWith(color: colors.muted),
              textAlign: TextAlign.center,
            ),
          ],
        ],
      ),
    );
  }
}
