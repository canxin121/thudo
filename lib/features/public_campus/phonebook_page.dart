import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:forui/forui.dart';
import 'package:material_ui/material_ui.dart';
import 'package:thukit/public_campus.dart';

import '../../core/core.dart' hide ThudoColors;
import '../../state/thukit_client_provider.dart';
import '../overview/overview_theme.dart';
import '../overview/widgets/overview_components.dart' as overview;

const String _phonebookWebUrl = 'https://93001.tsinghua.edu.cn/';

typedef PhonebookTopUnitsLoader = Future<List<PhonebookTopUnit>> Function();
typedef PhonebookSubUnitsLoader =
    Future<List<PhonebookSubUnit>> Function(String oneCompanyName);
typedef PhonebookAliasSearchLoader =
    Future<List<PhonebookEntry>> Function(String query);
typedef PhonebookUnitEntriesLoader =
    Future<List<PhonebookEntry>> Function(
      String oneCompanyName, {
      String? twoCompanyName,
    });

enum _PhonebookCategoryFilter {
  all('全部'),
  department('部门'),
  faculty('院系'),
  lifeService('生活服务');

  const _PhonebookCategoryFilter(this.label);

  final String label;

  bool matches(PhonebookTopUnit unit) {
    if (this == _PhonebookCategoryFilter.all) return true;
    final code = unit.companyTypeCode.trim();
    final type = unit.companyType.trim().toLowerCase();
    return switch (this) {
      _PhonebookCategoryFilter.all => true,
      _PhonebookCategoryFilter.department =>
        code == '1' || type == 'department' || type == '部门',
      _PhonebookCategoryFilter.faculty =>
        code == '2' ||
            type == 'school_or_faculty' ||
            type == 'schoolorfaculty' ||
            type == '院系',
      _PhonebookCategoryFilter.lifeService =>
        code == '4' ||
            type == 'life_service' ||
            type == 'lifeservice' ||
            type == '生活服务',
    };
  }
}

/// 93001 Campus Phonebook page (校内电话查号).
class PhonebookPage extends ConsumerStatefulWidget {
  const PhonebookPage({
    super.key,
    this.loadTopUnits,
    this.loadSubUnits,
    this.searchByAlias,
    this.loadEntriesByUnit,
  });

  final PhonebookTopUnitsLoader? loadTopUnits;
  final PhonebookSubUnitsLoader? loadSubUnits;
  final PhonebookAliasSearchLoader? searchByAlias;
  final PhonebookUnitEntriesLoader? loadEntriesByUnit;

  @override
  ConsumerState<PhonebookPage> createState() => _PhonebookPageState();
}

class _PhonebookPageState extends ConsumerState<PhonebookPage> {
  final TextEditingController _searchController = TextEditingController();

  _PhonebookCategoryFilter _selectedCategory = _PhonebookCategoryFilter.all;
  String _activeKeyword = '';

  List<PhonebookTopUnit> _topUnits = const <PhonebookTopUnit>[];
  List<PhonebookSubUnit> _subUnits = const <PhonebookSubUnit>[];
  List<PhonebookEntry> _entries = const <PhonebookEntry>[];

  PhonebookTopUnit? _selectedTopUnit;
  String? _selectedSubUnitName;
  bool _showingAllEntriesForTopUnit = false;

  bool _loadingTopUnits = true;
  bool _loadingDetail = false;
  String? _topUnitsError;
  String? _detailError;
  int _detailRequestGeneration = 0;

  @override
  void initState() {
    super.initState();
    unawaited(_fetchTopUnits());
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  Future<PublicCampusClient> _publicCampusClient() async {
    final client = await ref.read(thuKitClientProvider.future);
    return client.publicCampus;
  }

  Future<List<PhonebookTopUnit>> _callTopUnits() async {
    final loader = widget.loadTopUnits;
    if (loader != null) return loader();
    final api = await _publicCampusClient();
    return api.phonebookTopUnits();
  }

  Future<List<PhonebookSubUnit>> _callSubUnits(String oneCompanyName) async {
    final loader = widget.loadSubUnits;
    if (loader != null) return loader(oneCompanyName);
    final api = await _publicCampusClient();
    return api.phonebookSubUnits(oneCompanyName);
  }

  Future<List<PhonebookEntry>> _callSearchByAlias(String query) async {
    final loader = widget.searchByAlias;
    if (loader != null) return loader(query);
    final api = await _publicCampusClient();
    return api.phonebookSearchByAlias(query);
  }

  Future<List<PhonebookEntry>> _callListByUnit(
    String oneCompanyName, {
    String? twoCompanyName,
  }) async {
    final loader = widget.loadEntriesByUnit;
    if (loader != null) {
      return loader(oneCompanyName, twoCompanyName: twoCompanyName);
    }
    final api = await _publicCampusClient();
    return api.phonebookListByUnit(
      oneCompanyName,
      twoCompanyName: twoCompanyName,
    );
  }

  Future<void> _fetchTopUnits() async {
    setState(() {
      _loadingTopUnits = true;
      _topUnitsError = null;
    });

    try {
      final units = await _callTopUnits();
      if (!mounted) return;
      setState(() {
        _topUnits = units;
        _loadingTopUnits = false;
        _topUnitsError = null;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _loadingTopUnits = false;
        _topUnitsError = '加载单位目录失败：$error';
      });
    }
  }

  Future<void> _submitSearch() async {
    final keyword = _searchController.text.trim();
    if (keyword.isEmpty) {
      _clearSearch();
      return;
    }

    final generation = ++_detailRequestGeneration;
    setState(() {
      _activeKeyword = keyword;
      _selectedTopUnit = null;
      _selectedSubUnitName = null;
      _showingAllEntriesForTopUnit = false;
      _subUnits = const <PhonebookSubUnit>[];
      _entries = const <PhonebookEntry>[];
      _loadingDetail = true;
      _detailError = null;
    });

    try {
      final results = await _callSearchByAlias(keyword);
      if (!mounted || generation != _detailRequestGeneration) return;
      setState(() {
        _entries = results;
        _loadingDetail = false;
        _detailError = null;
      });
    } catch (error) {
      if (!mounted || generation != _detailRequestGeneration) return;
      setState(() {
        _loadingDetail = false;
        _detailError = '搜索电话失败：$error';
      });
    }
  }

  void _clearSearch() {
    _searchController.clear();
    if (_activeKeyword.isEmpty) {
      setState(() {});
      return;
    }
    _detailRequestGeneration++;
    setState(() {
      _activeKeyword = '';
      _entries = const <PhonebookEntry>[];
      _loadingDetail = false;
      _detailError = null;
    });
  }

  Future<void> _selectTopUnit(PhonebookTopUnit unit) async {
    final generation = ++_detailRequestGeneration;
    setState(() {
      _activeKeyword = '';
      _selectedTopUnit = unit;
      _selectedSubUnitName = null;
      _showingAllEntriesForTopUnit = false;
      _subUnits = const <PhonebookSubUnit>[];
      _entries = const <PhonebookEntry>[];
      _loadingDetail = true;
      _detailError = null;
    });

    try {
      final subUnits = await _callSubUnits(unit.name);
      if (!mounted || generation != _detailRequestGeneration) return;
      if (subUnits.isEmpty) {
        final entries = await _callListByUnit(unit.name);
        if (!mounted || generation != _detailRequestGeneration) return;
        setState(() {
          _subUnits = const <PhonebookSubUnit>[];
          _entries = entries;
          _showingAllEntriesForTopUnit = true;
          _loadingDetail = false;
          _detailError = null;
        });
      } else {
        setState(() {
          _subUnits = subUnits;
          _loadingDetail = false;
          _detailError = null;
        });
      }
    } catch (error) {
      if (!mounted || generation != _detailRequestGeneration) return;
      setState(() {
        _loadingDetail = false;
        _detailError = '加载「${unit.name}」下属单位失败：$error';
      });
    }
  }

  Future<void> _selectSubUnit(String? subUnitName) async {
    final topUnit = _selectedTopUnit;
    if (topUnit == null) return;

    final generation = ++_detailRequestGeneration;
    setState(() {
      _selectedSubUnitName = subUnitName;
      _showingAllEntriesForTopUnit = subUnitName == null;
      _entries = const <PhonebookEntry>[];
      _loadingDetail = true;
      _detailError = null;
    });

    try {
      final entries = await _callListByUnit(
        topUnit.name,
        twoCompanyName: subUnitName,
      );
      if (!mounted || generation != _detailRequestGeneration) return;
      setState(() {
        _entries = entries;
        _loadingDetail = false;
        _detailError = null;
      });
    } catch (error) {
      if (!mounted || generation != _detailRequestGeneration) return;
      setState(() {
        _loadingDetail = false;
        _detailError = '加载电话列表失败：$error';
      });
    }
  }

  void _backToTopUnits() {
    _detailRequestGeneration++;
    setState(() {
      _selectedTopUnit = null;
      _selectedSubUnitName = null;
      _showingAllEntriesForTopUnit = false;
      _subUnits = const <PhonebookSubUnit>[];
      _entries = const <PhonebookEntry>[];
      _loadingDetail = false;
      _detailError = null;
    });
  }

  void _backToSubUnits() {
    _detailRequestGeneration++;
    setState(() {
      _selectedSubUnitName = null;
      _showingAllEntriesForTopUnit = false;
      _entries = const <PhonebookEntry>[];
      _loadingDetail = false;
      _detailError = null;
    });
  }

  Future<void> _copyPhone(String phone) async {
    final trimmed = phone.trim();
    if (trimmed.isEmpty) return;
    await Clipboard.setData(ClipboardData(text: trimmed));
    if (!mounted) return;
    if (Scaffold.maybeOf(context) != null) {
      ScaffoldMessenger.maybeOf(context)
        ?..hideCurrentSnackBar()
        ..showSnackBar(
          SnackBar(
            content: Text('已复制号码：$trimmed'),
            duration: const Duration(seconds: 2),
          ),
        );
    } else {
      showThudoToast(context, '已复制号码：$trimmed');
    }
  }

  void _openWebPortal() {
    unawaited(
      openAuthenticatedWebView(
        context,
        title: '93001 校内电话查号',
        url: _phonebookWebUrl,
        subtitle: '后勤综合服务平台 93001',
      ),
    );
  }

  List<PhonebookTopUnit> get _filteredTopUnits => _topUnits
      .where((unit) => _selectedCategory.matches(unit))
      .toList(growable: false);

  String _categoryLabelForUnit(PhonebookTopUnit unit) {
    final code = unit.companyTypeCode.trim();
    final type = unit.companyType.trim().toLowerCase();
    if (code == '1' || type == 'department' || type == '部门') return '部门';
    if (code == '2' ||
        type == 'school_or_faculty' ||
        type == 'schoolorfaculty' ||
        type == '院系') {
      return '院系';
    }
    if (code == '4' ||
        type == 'life_service' ||
        type == 'lifeservice' ||
        type == '生活服务') {
      return '生活服务';
    }
    return unit.companyType.trim().isNotEmpty ? unit.companyType.trim() : '其他';
  }

  ({Color accent, ThudoStatusTone tone}) _categoryVisualForUnit(
    BuildContext context,
    OverviewColors colors,
    PhonebookTopUnit unit,
  ) {
    final tokens = ThudoThemeExtension.of(context);
    final code = unit.companyTypeCode.trim();
    final type = unit.companyType.trim().toLowerCase();
    if (code == '1' || type == 'department' || type == '部门') {
      return (accent: colors.primary, tone: ThudoStatusTone.primary);
    }
    if (code == '2' ||
        type == 'school_or_faculty' ||
        type == 'schoolorfaculty' ||
        type == '院系') {
      return (accent: tokens.info, tone: ThudoStatusTone.info);
    }
    if (code == '4' ||
        type == 'life_service' ||
        type == 'lifeservice' ||
        type == '生活服务') {
      return (accent: tokens.success, tone: ThudoStatusTone.success);
    }
    return (accent: colors.muted, tone: ThudoStatusTone.neutral);
  }

  Color _accentForLabel(BuildContext context, OverviewColors colors, String s) {
    final tokens = ThudoThemeExtension.of(context);
    final palette = <Color>[
      colors.primary,
      colors.violet,
      tokens.info,
      tokens.success,
      colors.amber,
    ];
    final hash = s.runes.fold<int>(0, (acc, r) => acc * 31 + r);
    return palette[hash.abs() % palette.length];
  }

  void _refreshCurrentView() {
    if (_activeKeyword.isNotEmpty) {
      unawaited(_submitSearch());
    } else if (_selectedTopUnit != null) {
      if (_selectedSubUnitName != null || _showingAllEntriesForTopUnit) {
        unawaited(_selectSubUnit(_selectedSubUnitName));
      } else {
        unawaited(_selectTopUnit(_selectedTopUnit!));
      }
    } else {
      unawaited(_fetchTopUnits());
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = ThudoColors.of(context);
    final isSearching = _activeKeyword.isNotEmpty;
    final inSubUnitsView =
        !isSearching &&
        _selectedTopUnit != null &&
        _selectedSubUnitName == null &&
        !_showingAllEntriesForTopUnit;
    final inEntriesView =
        !isSearching &&
        _selectedTopUnit != null &&
        (_selectedSubUnitName != null || _showingAllEntriesForTopUnit);

    return ThudoPageScaffold(
      title: const Text('93001 校内电话查号'),
      actions: [
        ThudoIconButton(
          tooltip: '刷新',
          onPressed: (_loadingTopUnits || _loadingDetail)
              ? null
              : _refreshCurrentView,
          icon: const Icon(Icons.refresh_rounded),
        ),
        ThudoIconButton(
          tooltip: '93001 网页版',
          onPressed: _openWebPortal,
          icon: const Icon(Icons.open_in_browser_rounded),
        ),
      ],
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 1120),
          child: ListView(
            padding: const EdgeInsets.fromLTRB(20, 16, 20, 32),
            children: [
              _buildSearchAndFilterHeader(context, colors),
              const SizedBox(height: 14),
              if (!isSearching && _selectedTopUnit != null) ...[
                _buildBreadcrumbBar(context, colors, inEntriesView),
                const SizedBox(height: 12),
              ],
              if (isSearching)
                _buildEntriesSection(
                  context,
                  colors,
                  emptyTitle: '未找到“$_activeKeyword”相关的校内电话',
                  emptySubtitle: '可尝试缩短关键词或通过下方单位目录逐级查找',
                )
              else if (inSubUnitsView)
                _buildSubUnitsSection(context, colors)
              else if (inEntriesView)
                _buildEntriesSection(
                  context,
                  colors,
                  emptyTitle: '该单位暂无公开电话记录',
                  emptySubtitle: '可返回上级单位或切换关键词搜索',
                )
              else
                _buildTopUnitsSection(context, colors),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildSearchAndFilterHeader(
    BuildContext context,
    OverviewColors colors,
  ) {
    return overview.ThudoSurface(
      leadingAccentColor: colors.primary,
      padding: const EdgeInsets.fromLTRB(18, 14, 14, 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: ThudoTextField(
                  key: const Key('phonebook_search_field'),
                  controller: _searchController,
                  hint: '搜索单位简称、科室或业务关键词（如：教务、校医院）',
                  textInputAction: TextInputAction.search,
                  onSubmitted: (_) => _submitSearch(),
                  onChanged: (_) => setState(() {}),
                  prefixIcon: const Icon(Icons.search_rounded, size: 18),
                  suffixIcon: _searchController.text.isEmpty
                      ? null
                      : ThudoIconButton(
                          tooltip: '清空搜索',
                          onPressed: _clearSearch,
                          icon: const Icon(Icons.close_rounded, size: 16),
                        ),
                ),
              ),
              const SizedBox(width: 10),
              ThudoButton(
                key: const Key('phonebook_search_button'),
                variant: FButtonVariant.primary,
                size: FButtonSizeVariant.sm,
                onPress: _submitSearch,
                prefix: const Icon(Icons.search_rounded, size: 16),
                child: const Text('搜索'),
              ),
            ],
          ),
          const SizedBox(height: 12),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: [
                for (final filter in _PhonebookCategoryFilter.values) ...[
                  ThudoFilterPill(
                    key: ValueKey<String>('phonebook_filter_${filter.name}'),
                    label: filter.label,
                    selected:
                        _activeKeyword.isEmpty && _selectedCategory == filter,
                    onPressed: () {
                      if (_activeKeyword.isNotEmpty) {
                        _clearSearch();
                      }
                      if (_selectedTopUnit != null) {
                        _backToTopUnits();
                      }
                      setState(() {
                        _selectedCategory = filter;
                      });
                    },
                  ),
                  const SizedBox(width: 8),
                ],
              ],
            ),
          ),
          if (_activeKeyword.isNotEmpty) ...[
            const SizedBox(height: 10),
            Row(
              children: [
                Icon(Icons.filter_alt_outlined, size: 15, color: colors.muted),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    '正在搜索“$_activeKeyword”'
                    '${!_loadingDetail ? '（共 ${_entries.length} 条结果）' : ''}',
                    style: Theme.of(
                      context,
                    ).textTheme.bodySmall?.copyWith(color: colors.muted),
                  ),
                ),
                ThudoButton(
                  variant: FButtonVariant.ghost,
                  size: FButtonSizeVariant.xs,
                  onPress: _clearSearch,
                  child: const Text('清除搜索'),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildBreadcrumbBar(
    BuildContext context,
    OverviewColors colors,
    bool inEntriesView,
  ) {
    final topUnit = _selectedTopUnit!;
    final tokens = ThudoThemeExtension.of(context);
    return overview.ThudoSurface(
      leadingAccentColor: tokens.info,
      padding: const EdgeInsets.fromLTRB(18, 10, 14, 10),
      child: Wrap(
        spacing: 6,
        runSpacing: 6,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          ThudoButton(
            key: const Key('phonebook_back_root'),
            variant: FButtonVariant.ghost,
            size: FButtonSizeVariant.xs,
            onPress: _backToTopUnits,
            prefix: const Icon(Icons.arrow_back_rounded, size: 15),
            child: const Text('全部单位'),
          ),
          Icon(Icons.chevron_right_rounded, size: 16, color: colors.muted),
          if (inEntriesView && _subUnits.isNotEmpty)
            ThudoStatusPill(
              key: const Key('phonebook_back_subunits'),
              icon: Icons.apartment_rounded,
              label: topUnit.name,
              tone: ThudoStatusTone.neutral,
              onTap: _backToSubUnits,
            )
          else
            ThudoStatusPill(
              icon: Icons.apartment_rounded,
              label: topUnit.name,
              tone: ThudoStatusTone.primary,
            ),
          if (_selectedSubUnitName != null) ...[
            Icon(Icons.chevron_right_rounded, size: 16, color: colors.muted),
            ThudoStatusPill(
              icon: Icons.meeting_room_outlined,
              label: _selectedSubUnitName!,
              tone: ThudoStatusTone.primary,
            ),
          ] else if (_showingAllEntriesForTopUnit && _subUnits.isNotEmpty) ...[
            Icon(Icons.chevron_right_rounded, size: 16, color: colors.muted),
            const ThudoStatusPill(
              icon: Icons.list_alt_rounded,
              label: '全部电话',
              tone: ThudoStatusTone.primary,
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildTopUnitsSection(BuildContext context, OverviewColors colors) {
    if (_loadingTopUnits) {
      return const _PhonebookStatusCard(
        icon: Icons.contact_phone_outlined,
        title: '正在加载校内单位目录…',
        loading: true,
      );
    }
    if (_topUnitsError != null) {
      return _PhonebookErrorCard(
        message: _topUnitsError!,
        onRetry: _fetchTopUnits,
        onOpenWebView: _openWebPortal,
      );
    }

    final units = _filteredTopUnits;
    if (units.isEmpty) {
      return const _PhonebookStatusCard(
        icon: Icons.apartment_rounded,
        title: '当前分类下暂无单位',
        subtitle: '可切换其他分类或直接使用关键词搜索',
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.only(left: 4, bottom: 8),
          child: Text(
            '${_selectedCategory.label}（${units.length} 个单位）',
            style: Theme.of(
              context,
            ).textTheme.bodySmall?.copyWith(color: colors.muted),
          ),
        ),
        for (final unit in units) ...[
          Builder(
            builder: (context) {
              final visual = _categoryVisualForUnit(context, colors, unit);
              return overview.ThudoSurface(
                leadingAccentColor: visual.accent,
                padding: EdgeInsets.zero,
                child: ListTile(
                  contentPadding: const EdgeInsets.fromLTRB(18, 6, 14, 6),
                  leading: _SoftMonogramBadge(
                    label: unit.name,
                    accentColor: visual.accent,
                  ),
                  title: Text(
                    unit.name,
                    style: Theme.of(context).textTheme.titleSmall?.copyWith(
                      fontWeight: FontWeight.w600,
                      color: colors.ink,
                    ),
                  ),
                  subtitle: Padding(
                    padding: const EdgeInsets.only(top: 4),
                    child: Align(
                      alignment: Alignment.centerLeft,
                      child: ThudoStatusPill(
                        label: _categoryLabelForUnit(unit),
                        tone: visual.tone,
                        compact: true,
                      ),
                    ),
                  ),
                  trailing: Icon(
                    Icons.chevron_right_rounded,
                    color: colors.muted,
                  ),
                  onTap: () => _selectTopUnit(unit),
                ),
              );
            },
          ),
          const SizedBox(height: 8),
        ],
      ],
    );
  }

  Widget _buildSubUnitsSection(BuildContext context, OverviewColors colors) {
    if (_loadingDetail) {
      return const _PhonebookStatusCard(
        icon: Icons.account_tree_outlined,
        title: '正在加载下属科室…',
        loading: true,
      );
    }
    if (_detailError != null) {
      return _PhonebookErrorCard(
        message: _detailError!,
        onRetry: () => _selectTopUnit(_selectedTopUnit!),
        onOpenWebView: _openWebPortal,
      );
    }

    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        overview.ThudoSurface(
          leadingAccentColor: colors.primary,
          padding: EdgeInsets.zero,
          child: ListTile(
            key: const Key('phonebook_view_all_in_top_unit'),
            contentPadding: const EdgeInsets.fromLTRB(18, 6, 14, 6),
            leading: Container(
              width: 36,
              height: 36,
              decoration: BoxDecoration(
                color: colors.primary.withValues(alpha: isDark ? 0.20 : 0.12),
                shape: BoxShape.circle,
                border: Border.all(
                  color: colors.primary.withValues(alpha: isDark ? 0.30 : 0.22),
                  width: 0.8,
                ),
              ),
              alignment: Alignment.center,
              child: Icon(
                Icons.list_alt_rounded,
                size: 18,
                color: colors.primary,
              ),
            ),
            title: Text(
              '查看「${_selectedTopUnit!.name}」全部电话',
              style: Theme.of(context).textTheme.titleSmall?.copyWith(
                color: colors.primary,
                fontWeight: FontWeight.w600,
              ),
            ),
            trailing: Icon(Icons.chevron_right_rounded, color: colors.muted),
            onTap: () => _selectSubUnit(null),
          ),
        ),
        const SizedBox(height: 10),
        for (final sub in _subUnits) ...[
          Builder(
            builder: (context) {
              final subAccent = _accentForLabel(context, colors, sub.name);
              return overview.ThudoSurface(
                leadingAccentColor: subAccent,
                padding: EdgeInsets.zero,
                child: ListTile(
                  contentPadding: const EdgeInsets.fromLTRB(18, 6, 14, 6),
                  leading: _SoftMonogramBadge(
                    label: sub.name,
                    accentColor: subAccent,
                  ),
                  title: Text(
                    sub.name,
                    style: Theme.of(context).textTheme.titleSmall?.copyWith(
                      fontWeight: FontWeight.w600,
                      color: colors.ink,
                    ),
                  ),
                  trailing: Icon(
                    Icons.chevron_right_rounded,
                    color: colors.muted,
                  ),
                  onTap: () => _selectSubUnit(sub.name),
                ),
              );
            },
          ),
          const SizedBox(height: 8),
        ],
      ],
    );
  }

  Widget _buildEntriesSection(
    BuildContext context,
    OverviewColors colors, {
    required String emptyTitle,
    required String emptySubtitle,
  }) {
    if (_loadingDetail) {
      return const _PhonebookStatusCard(
        icon: Icons.phone_in_talk_outlined,
        title: '正在查询电话条目…',
        loading: true,
      );
    }
    if (_detailError != null) {
      return _PhonebookErrorCard(
        message: _detailError!,
        onRetry: _refreshCurrentView,
        onOpenWebView: _openWebPortal,
      );
    }
    if (_entries.isEmpty) {
      return _PhonebookStatusCard(
        icon: Icons.phone_disabled_outlined,
        title: emptyTitle,
        subtitle: emptySubtitle,
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final entry in _entries) ...[
          _PhonebookEntryCard(
            entry: entry,
            colors: colors,
            onCopyPhone: _copyPhone,
          ),
          const SizedBox(height: 10),
        ],
      ],
    );
  }
}

class _PhonebookEntryCard extends StatelessWidget {
  const _PhonebookEntryCard({
    required this.entry,
    required this.colors,
    required this.onCopyPhone,
  });

  final PhonebookEntry entry;
  final OverviewColors colors;
  final Future<void> Function(String phone) onCopyPhone;

  String get _displayTitle {
    final alias = entry.companyAlias?.trim() ?? '';
    final two = entry.twoCompanyName?.trim() ?? '';
    final one = entry.oneCompanyName?.trim() ?? '';
    if (alias.isNotEmpty) return alias;
    if (two.isNotEmpty) return two;
    if (one.isNotEmpty) return one;
    return '未命名单位';
  }

  String? get _unitBreadcrumb {
    final parts = <String>[
      if ((entry.oneCompanyName?.trim() ?? '').isNotEmpty)
        entry.oneCompanyName!.trim(),
      if ((entry.twoCompanyName?.trim() ?? '').isNotEmpty &&
          entry.twoCompanyName!.trim() != entry.oneCompanyName?.trim())
        entry.twoCompanyName!.trim(),
    ];
    if (parts.isEmpty) return null;
    final joined = parts.join(' · ');
    if (joined == _displayTitle) return null;
    return joined;
  }

  Color _avatarAccent(BuildContext context) {
    final tokens = ThudoThemeExtension.of(context);
    final palette = <Color>[
      colors.primary,
      colors.violet,
      tokens.info,
      tokens.success,
      colors.amber,
    ];
    final hash = _displayTitle.runes.fold<int>(0, (acc, r) => acc * 31 + r);
    return palette[hash.abs() % palette.length];
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final phones = <String>[
      if ((entry.phone1?.trim() ?? '').isNotEmpty) entry.phone1!.trim(),
      if ((entry.phone2?.trim() ?? '').isNotEmpty &&
          entry.phone2!.trim() != entry.phone1?.trim())
        entry.phone2!.trim(),
    ];
    final location = entry.location?.trim() ?? '';
    final address = entry.address?.trim() ?? '';
    final matters = entry.handlingMatters?.trim() ?? '';
    final avatarColor = _avatarAccent(context);

    return overview.ThudoSurface(
      leadingAccentColor: avatarColor,
      padding: const EdgeInsets.fromLTRB(18, 15, 16, 15),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              _SoftMonogramBadge(
                label: _displayTitle,
                accentColor: avatarColor,
                fallbackChar: '电',
              ),
              const SizedBox(width: 11),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      _displayTitle,
                      style: theme.textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.w700,
                        color: colors.ink,
                      ),
                    ),
                    if (_unitBreadcrumb != null) ...[
                      const SizedBox(height: 5),
                      ThudoStatusPill(
                        icon: Icons.apartment_rounded,
                        label: _unitBreadcrumb!,
                        tone: ThudoStatusTone.neutral,
                        compact: true,
                      ),
                    ],
                  ],
                ),
              ),
            ],
          ),
          if (phones.isNotEmpty) ...[
            const SizedBox(height: 11),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final phone in phones)
                  Tooltip(
                    message: '点击复制号码',
                    child: DefaultTextStyle.merge(
                      style: const TextStyle(
                        fontFeatures: [FontFeature.tabularFigures()],
                      ),
                      child: ThudoStatusPill(
                        icon: Icons.phone_rounded,
                        label: phone,
                        tone: ThudoStatusTone.primary,
                        onTap: () => onCopyPhone(phone),
                      ),
                    ),
                  ),
              ],
            ),
          ],
          if (location.isNotEmpty) ...[
            const SizedBox(height: 10),
            _MetadataRow(
              icon: Icons.location_on_outlined,
              label: '办公地点',
              value: location,
              colors: colors,
            ),
          ],
          if (address.isNotEmpty && address != location) ...[
            const SizedBox(height: 6),
            _MetadataRow(
              icon: Icons.place_outlined,
              label: '详细地址',
              value: address,
              colors: colors,
            ),
          ],
          if (matters.isNotEmpty) ...[
            const SizedBox(height: 10),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
              decoration: BoxDecoration(
                color: colors.surfaceSubtle,
                borderRadius: BorderRadius.circular(10),
                border: Border.all(
                  color: colors.border.withValues(alpha: 0.7),
                  width: 0.75,
                ),
              ),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Padding(
                    padding: const EdgeInsets.only(top: 2),
                    child: Icon(
                      Icons.assignment_outlined,
                      size: 14,
                      color: colors.muted,
                    ),
                  ),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      '办理事项：$matters',
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: colors.ink,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _SoftMonogramBadge extends StatelessWidget {
  const _SoftMonogramBadge({
    required this.label,
    required this.accentColor,
    this.fallbackChar = '单',
  });

  final String label;
  final Color accentColor;
  final String fallbackChar;

  String get _initial {
    final trimmed = label.trim();
    if (trimmed.isEmpty) return fallbackChar;
    return String.fromCharCode(trimmed.runes.first);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    return Container(
      width: 36,
      height: 36,
      decoration: BoxDecoration(
        color: accentColor.withValues(alpha: isDark ? 0.20 : 0.12),
        shape: BoxShape.circle,
        border: Border.all(
          color: accentColor.withValues(alpha: isDark ? 0.32 : 0.24),
          width: 0.8,
        ),
      ),
      alignment: Alignment.center,
      child: Text(
        _initial,
        style: theme.textTheme.titleSmall?.copyWith(
          color: accentColor,
          fontWeight: FontWeight.w700,
        ),
      ),
    );
  }
}

class _MetadataRow extends StatelessWidget {
  const _MetadataRow({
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
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.only(top: 2),
          child: Icon(icon, size: 15, color: colors.muted),
        ),
        const SizedBox(width: 6),
        Expanded(
          child: Text(
            '$label：$value',
            style: Theme.of(
              context,
            ).textTheme.bodySmall?.copyWith(color: colors.ink),
          ),
        ),
      ],
    );
  }
}

class _PhonebookStatusCard extends StatelessWidget {
  const _PhonebookStatusCard({
    required this.icon,
    required this.title,
    this.subtitle,
    this.loading = false,
  });

  final IconData icon;
  final String title;
  final String? subtitle;
  final bool loading;

  @override
  Widget build(BuildContext context) {
    final colors = ThudoColors.of(context);
    final tokens = ThudoThemeExtension.of(context);
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final accent = loading ? tokens.info : colors.borderStrong;

    return overview.ThudoSurface(
      leadingAccentColor: accent,
      padding: const EdgeInsets.fromLTRB(24, 24, 22, 24),
      child: Column(
        children: [
          Container(
            width: 44,
            height: 44,
            decoration: BoxDecoration(
              color: accent.withValues(alpha: isDark ? 0.20 : 0.12),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(
                color: accent.withValues(alpha: isDark ? 0.30 : 0.20),
                width: 0.75,
              ),
            ),
            alignment: Alignment.center,
            child: loading
                ? const ThudoActivityIndicator(size: 20)
                : Icon(icon, size: 22, color: colors.muted),
          ),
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

class _PhonebookErrorCard extends StatelessWidget {
  const _PhonebookErrorCard({
    required this.message,
    required this.onRetry,
    required this.onOpenWebView,
  });

  final String message;
  final VoidCallback onRetry;
  final VoidCallback onOpenWebView;

  @override
  Widget build(BuildContext context) {
    final tokens = ThudoThemeExtension.of(context);
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return overview.ThudoSurface(
      leadingAccentColor: tokens.danger,
      padding: const EdgeInsets.fromLTRB(22, 22, 20, 22),
      child: Column(
        children: [
          Container(
            width: 44,
            height: 44,
            decoration: BoxDecoration(
              color: tokens.danger.withValues(alpha: isDark ? 0.20 : 0.12),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(
                color: tokens.danger.withValues(alpha: isDark ? 0.30 : 0.20),
                width: 0.75,
              ),
            ),
            alignment: Alignment.center,
            child: Icon(
              Icons.cloud_off_outlined,
              size: 22,
              color: tokens.danger,
            ),
          ),
          const SizedBox(height: 8),
          const ThudoStatusPill(
            icon: Icons.warning_amber_rounded,
            label: '加载异常',
            tone: ThudoStatusTone.danger,
            compact: true,
          ),
          const SizedBox(height: 8),
          Text(message, textAlign: TextAlign.center),
          const SizedBox(height: 14),
          Wrap(
            spacing: 10,
            runSpacing: 8,
            alignment: WrapAlignment.center,
            children: [
              ThudoButton(
                variant: FButtonVariant.primary,
                size: FButtonSizeVariant.sm,
                onPress: onRetry,
                prefix: const Icon(Icons.refresh_rounded, size: 16),
                child: const Text('重试'),
              ),
              ThudoButton(
                variant: FButtonVariant.outline,
                size: FButtonSizeVariant.sm,
                onPress: onOpenWebView,
                prefix: const Icon(Icons.open_in_browser_rounded, size: 16),
                child: const Text('网页版查看'),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
