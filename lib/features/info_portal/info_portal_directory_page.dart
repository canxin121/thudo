import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:forui/forui.dart';
import 'package:material_ui/material_ui.dart';
import 'package:thukit/info_portal.dart';

import '../../core/core.dart' hide ThudoColors;
import '../../state/thukit_info_portal_controller.dart';
import '../overview/overview_theme.dart';

const String _roamingAppBaseUrl =
    'https://info.tsinghua.edu.cn/f/info/portal_fg/common/roamingToApp?yyfwid=';

/// INFO Portal App Directory & Department Service Phonebook page.
class InfoPortalDirectoryPage extends ConsumerStatefulWidget {
  const InfoPortalDirectoryPage({super.key, this.initialTabIndex = 0});

  final int initialTabIndex;

  @override
  ConsumerState<InfoPortalDirectoryPage> createState() =>
      _InfoPortalDirectoryPageState();
}

class _InfoPortalDirectoryPageState
    extends ConsumerState<InfoPortalDirectoryPage> {
  final TextEditingController _appSearchController = TextEditingController();
  final TextEditingController _deptSearchController = TextEditingController();

  String _appQuery = '';
  String? _selectedCategory;
  bool _favoritesOnly = false;
  final Map<String, bool> _favoriteOverrides = <String, bool>{};
  final Set<String> _togglingAppIds = <String>{};

  String _deptQuery = '';
  final Set<String> _expandedUnitCodes = <String>{};

  @override
  void dispose() {
    _appSearchController.dispose();
    _deptSearchController.dispose();
    super.dispose();
  }

  void _refreshAll() {
    setState(() {
      _favoriteOverrides.clear();
    });
    ref.invalidate(infoPortalAppsCatalogProvider);
    ref.invalidate(infoDepartmentGuideUnitsProvider);
    for (final code in _expandedUnitCodes) {
      ref.invalidate(infoDepartmentPhonebookProvider(code));
    }
  }

  bool _isAppFavorited(PortalAppEntry app) =>
      _favoriteOverrides[app.yyfwId] ?? app.isFavorited;

  Future<void> _toggleAppFavorite(PortalAppEntry app) async {
    if (_togglingAppIds.contains(app.yyfwId)) return;
    final previous = _isAppFavorited(app);
    final next = !previous;

    setState(() {
      _togglingAppIds.add(app.yyfwId);
      _favoriteOverrides[app.yyfwId] = next;
    });

    try {
      final client = await ref.read(thuKitInfoPortalProvider.future);
      await client.setPortalAppFavorite(app.yyfwId, favorited: next);
      if (!mounted) return;
      showThudoToast(context, next ? '已收藏“${app.name}”' : '已取消收藏“${app.name}”');
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _favoriteOverrides[app.yyfwId] = previous;
      });
      showThudoToast(context, infoPortalFailureMessage(error));
    } finally {
      if (mounted) {
        setState(() {
          _togglingAppIds.remove(app.yyfwId);
        });
      }
    }
  }

  void _openPortalApp(PortalAppEntry app) {
    final url = '$_roamingAppBaseUrl${Uri.encodeQueryComponent(app.yyfwId)}';
    unawaited(
      openAuthenticatedWebView(
        context,
        title: app.name,
        url: url,
        subtitle: app.departmentName ?? app.categoryName,
      ),
    );
  }

  void _toggleDepartmentExpanded(String unitCode) {
    setState(() {
      if (!_expandedUnitCodes.add(unitCode)) {
        _expandedUnitCodes.remove(unitCode);
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    return ThudoPageScaffold(
      title: const Text('信息门户导航与黄页'),
      actions: [
        ThudoIconButton(
          tooltip: '刷新',
          onPressed: _refreshAll,
          icon: const Icon(Icons.refresh_rounded),
        ),
      ],
      child: Column(
        children: [
          Expanded(
            child: ThudoTabs(
              initialIndex: widget.initialTabIndex.clamp(0, 1).toInt(),
              scrollable: false,
              expands: true,
              tabs: [
                ThudoTabItem(
                  label: '应用导航',
                  child: _buildAppsCatalogTab(context),
                ),
                ThudoTabItem(
                  label: '院系服务与电话',
                  child: _buildDepartmentGuideTab(context),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildAppsCatalogTab(BuildContext context) {
    final catalogState = ref.watch(infoPortalAppsCatalogProvider);
    final colors = ThudoColors.of(context);

    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 1120),
        child: catalogState.when(
          loading: () => ListView(
            padding: const EdgeInsets.fromLTRB(20, 18, 20, 32),
            children: const [
              _DirectoryStatusCard(
                icon: Icons.apps_rounded,
                title: '正在加载全部学生应用目录…',
                loading: true,
              ),
            ],
          ),
          error: (error, _) => ListView(
            padding: const EdgeInsets.fromLTRB(20, 18, 20, 32),
            children: [
              _DirectoryErrorCard(
                message: infoPortalFailureMessage(error),
                onRetry: () => ref.invalidate(infoPortalAppsCatalogProvider),
              ),
            ],
          ),
          data: (groups) {
            final normalizedQuery = _appQuery.trim().toLowerCase();
            final categories = groups
                .map((group) => group.categoryName)
                .where((name) => name.isNotEmpty)
                .toList(growable: false);

            final filteredGroups = <PortalAppCategoryGroup>[];
            var totalAppsCount = 0;
            var matchedAppsCount = 0;

            for (final group in groups) {
              totalAppsCount += group.apps.length;
              if (_selectedCategory != null &&
                  group.categoryName != _selectedCategory) {
                continue;
              }
              final matched = group.apps
                  .where((app) {
                    if (_favoritesOnly && !_isAppFavorited(app)) {
                      return false;
                    }
                    if (normalizedQuery.isEmpty) return true;
                    return _matchesAppQuery(app, normalizedQuery);
                  })
                  .toList(growable: false);

              if (matched.isNotEmpty) {
                matchedAppsCount += matched.length;
                filteredGroups.add(
                  PortalAppCategoryGroup(
                    categoryName: group.categoryName,
                    apps: matched,
                  ),
                );
              }
            }

            return ListView(
              padding: const EdgeInsets.fromLTRB(20, 16, 20, 32),
              children: [
                ThudoSurface(
                  padding: const EdgeInsets.all(14),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      ThudoTextField(
                        key: const Key('info_portal_apps_search_field'),
                        controller: _appSearchController,
                        hint: '搜索应用名称、英文名或归属部门（共 $totalAppsCount 项）',
                        prefixIcon: const Icon(Icons.search_rounded, size: 18),
                        suffixIcon: _appQuery.isEmpty
                            ? null
                            : ThudoIconButton(
                                tooltip: '清空搜索',
                                onPressed: () {
                                  _appSearchController.clear();
                                  setState(() => _appQuery = '');
                                },
                                icon: const Icon(Icons.close_rounded, size: 16),
                              ),
                        onChanged: (value) => setState(() => _appQuery = value),
                      ),
                      const SizedBox(height: 12),
                      SingleChildScrollView(
                        scrollDirection: Axis.horizontal,
                        child: Row(
                          children: [
                            ThudoFilterPill(
                              label: '全部',
                              selected:
                                  !_favoritesOnly && _selectedCategory == null,
                              onPressed: () => setState(() {
                                _favoritesOnly = false;
                                _selectedCategory = null;
                              }),
                            ),
                            const SizedBox(width: 8),
                            ThudoFilterPill(
                              label: '仅看收藏',
                              icon: Icons.star_rounded,
                              selected: _favoritesOnly,
                              onPressed: () => setState(() {
                                _favoritesOnly = !_favoritesOnly;
                              }),
                            ),
                            const SizedBox(width: 8),
                            for (final category in categories) ...[
                              ThudoFilterPill(
                                label: category,
                                selected: _selectedCategory == category,
                                onPressed: () => setState(() {
                                  _selectedCategory =
                                      _selectedCategory == category
                                      ? null
                                      : category;
                                }),
                              ),
                              const SizedBox(width: 8),
                            ],
                          ],
                        ),
                      ),
                      if (normalizedQuery.isNotEmpty ||
                          _selectedCategory != null ||
                          _favoritesOnly) ...[
                        const SizedBox(height: 10),
                        Text(
                          '已筛选出 $matchedAppsCount / $totalAppsCount 个应用',
                          style: Theme.of(
                            context,
                          ).textTheme.bodySmall?.copyWith(color: colors.muted),
                        ),
                      ],
                    ],
                  ),
                ),
                const SizedBox(height: 14),
                if (filteredGroups.isEmpty)
                  _DirectoryStatusCard(
                    icon: _favoritesOnly
                        ? Icons.star_border_rounded
                        : Icons.search_off_rounded,
                    title: _favoritesOnly ? '当前筛选下暂无收藏应用' : '未找到匹配的应用',
                    subtitle: '请调整关键词或切换分类筛选条件。',
                  )
                else
                  for (final group in filteredGroups) ...[
                    Padding(
                      padding: const EdgeInsets.only(
                        top: 6,
                        bottom: 8,
                        left: 4,
                      ),
                      child: Row(
                        children: [
                          Container(
                            width: 4,
                            height: 16,
                            decoration: BoxDecoration(
                              color: colors.primary,
                              borderRadius: BorderRadius.circular(2),
                            ),
                          ),
                          const SizedBox(width: 8),
                          Text(
                            group.categoryName.isEmpty
                                ? '其他应用'
                                : group.categoryName,
                            style: Theme.of(context).textTheme.titleSmall
                                ?.copyWith(
                                  fontWeight: FontWeight.w700,
                                  color: colors.ink,
                                ),
                          ),
                          const SizedBox(width: 8),
                          Text(
                            '${group.apps.length} 项',
                            style: Theme.of(context).textTheme.bodySmall
                                ?.copyWith(color: colors.muted),
                          ),
                        ],
                      ),
                    ),
                    ThudoSurface(
                      padding: EdgeInsets.zero,
                      child: Column(
                        children: [
                          for (var i = 0; i < group.apps.length; i++) ...[
                            if (i > 0) const ThudoDivider(),
                            _PortalAppTile(
                              app: group.apps[i],
                              favorited: _isAppFavorited(group.apps[i]),
                              togglingFavorite: _togglingAppIds.contains(
                                group.apps[i].yyfwId,
                              ),
                              onTap: () => _openPortalApp(group.apps[i]),
                              onToggleFavorite: () =>
                                  _toggleAppFavorite(group.apps[i]),
                            ),
                          ],
                        ],
                      ),
                    ),
                    const SizedBox(height: 14),
                  ],
              ],
            );
          },
        ),
      ),
    );
  }

  Widget _buildDepartmentGuideTab(BuildContext context) {
    final unitsState = ref.watch(infoDepartmentGuideUnitsProvider);
    final colors = ThudoColors.of(context);

    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 1120),
        child: unitsState.when(
          loading: () => ListView(
            padding: const EdgeInsets.fromLTRB(20, 18, 20, 32),
            children: const [
              _DirectoryStatusCard(
                icon: Icons.contact_phone_outlined,
                title: '正在加载院系与部门列表…',
                loading: true,
              ),
            ],
          ),
          error: (error, _) => ListView(
            padding: const EdgeInsets.fromLTRB(20, 18, 20, 32),
            children: [
              _DirectoryErrorCard(
                message: infoPortalFailureMessage(error),
                onRetry: () => ref.invalidate(infoDepartmentGuideUnitsProvider),
              ),
            ],
          ),
          data: (units) {
            final normalizedQuery = _deptQuery.trim().toLowerCase();
            final filteredUnits = normalizedQuery.isEmpty
                ? units
                : units
                      .where(
                        (unit) =>
                            unit.name.toLowerCase().contains(normalizedQuery) ||
                            unit.code.toLowerCase().contains(normalizedQuery),
                      )
                      .toList(growable: false);

            return ListView(
              padding: const EdgeInsets.fromLTRB(20, 16, 20, 32),
              children: [
                ThudoSurface(
                  padding: const EdgeInsets.all(14),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      ThudoTextField(
                        key: const Key('info_portal_dept_search_field'),
                        controller: _deptSearchController,
                        hint: '搜索院系或部处名称（共 ${units.length} 个单位）',
                        prefixIcon: const Icon(Icons.search_rounded, size: 18),
                        suffixIcon: _deptQuery.isEmpty
                            ? null
                            : ThudoIconButton(
                                tooltip: '清空搜索',
                                onPressed: () {
                                  _deptSearchController.clear();
                                  setState(() => _deptQuery = '');
                                },
                                icon: const Icon(Icons.close_rounded, size: 16),
                              ),
                        onChanged: (value) =>
                            setState(() => _deptQuery = value),
                      ),
                      const SizedBox(height: 8),
                      Text(
                        '点击任一院系或部门即可展开查询办公电话、地点与职责，点击电话号码一键复制。',
                        style: Theme.of(
                          context,
                        ).textTheme.bodySmall?.copyWith(color: colors.muted),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 14),
                if (filteredUnits.isEmpty)
                  const _DirectoryStatusCard(
                    icon: Icons.domain_disabled_rounded,
                    title: '未找到匹配的院系或部门',
                    subtitle: '请尝试输入其他关键词。',
                  )
                else
                  for (final unit in filteredUnits) ...[
                    _DepartmentUnitCard(
                      unit: unit,
                      expanded: _expandedUnitCodes.contains(unit.code),
                      onToggle: () => _toggleDepartmentExpanded(unit.code),
                    ),
                    const SizedBox(height: 10),
                  ],
              ],
            );
          },
        ),
      ),
    );
  }
}

class _PortalAppTile extends StatelessWidget {
  const _PortalAppTile({
    required this.app,
    required this.favorited,
    required this.togglingFavorite,
    required this.onTap,
    required this.onToggleFavorite,
  });

  final PortalAppEntry app;
  final bool favorited;
  final bool togglingFavorite;
  final VoidCallback onTap;
  final VoidCallback onToggleFavorite;

  @override
  Widget build(BuildContext context) {
    final colors = ThudoColors.of(context);
    final subtitleParts = <String>[
      if (app.departmentName != null && app.departmentName!.trim().isNotEmpty)
        app.departmentName!.trim(),
      if (app.subcategoryName != null &&
          app.subcategoryName!.trim().isNotEmpty &&
          app.subcategoryName!.trim() != app.categoryName?.trim())
        app.subcategoryName!.trim(),
    ];

    return ThudoTappable(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
        child: Row(
          children: [
            Container(
              width: 36,
              height: 36,
              decoration: BoxDecoration(
                color: colors.primarySoft,
                borderRadius: BorderRadius.circular(10),
              ),
              child: Icon(
                Icons.open_in_browser_rounded,
                size: 18,
                color: colors.primary,
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Flexible(
                        child: Text(
                          app.name,
                          style: Theme.of(context).textTheme.bodyMedium
                              ?.copyWith(
                                fontWeight: FontWeight.w600,
                                color: colors.ink,
                              ),
                        ),
                      ),
                      if (app.mobileFriendly) ...[
                        const SizedBox(width: 6),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 6,
                            vertical: 2,
                          ),
                          decoration: BoxDecoration(
                            color: colors.surfaceSubtle,
                            borderRadius: BorderRadius.circular(999),
                          ),
                          child: Text(
                            '移动端适配',
                            style: Theme.of(context).textTheme.labelSmall
                                ?.copyWith(color: colors.muted, fontSize: 10),
                          ),
                        ),
                      ],
                    ],
                  ),
                  if (subtitleParts.isNotEmpty) ...[
                    const SizedBox(height: 3),
                    Text(
                      subtitleParts.join(' · '),
                      style: Theme.of(
                        context,
                      ).textTheme.bodySmall?.copyWith(color: colors.muted),
                    ),
                  ],
                ],
              ),
            ),
            const SizedBox(width: 8),
            ThudoIconButton(
              tooltip: favorited ? '取消收藏' : '收藏应用',
              onPressed: togglingFavorite ? null : onToggleFavorite,
              icon: Icon(
                favorited ? Icons.star_rounded : Icons.star_border_rounded,
                color: favorited ? colors.amber : colors.muted,
              ),
            ),
            Icon(Icons.chevron_right_rounded, size: 18, color: colors.faint),
          ],
        ),
      ),
    );
  }
}

class _DepartmentUnitCard extends StatelessWidget {
  const _DepartmentUnitCard({
    required this.unit,
    required this.expanded,
    required this.onToggle,
  });

  final DepartmentGuideUnit unit;
  final bool expanded;
  final VoidCallback onToggle;

  @override
  Widget build(BuildContext context) {
    final colors = ThudoColors.of(context);
    return ThudoSurface(
      padding: EdgeInsets.zero,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          ThudoTappable(
            onTap: onToggle,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
              child: Row(
                children: [
                  Icon(
                    Icons.apartment_rounded,
                    size: 18,
                    color: expanded ? colors.primary : colors.muted,
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      unit.name,
                      style: Theme.of(context).textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.w600,
                        color: colors.ink,
                      ),
                    ),
                  ),
                  Icon(
                    expanded
                        ? Icons.expand_less_rounded
                        : Icons.expand_more_rounded,
                    color: colors.muted,
                  ),
                ],
              ),
            ),
          ),
          if (expanded) ...[
            const ThudoDivider(),
            _DepartmentPhonebookSection(unitCode: unit.code),
          ],
        ],
      ),
    );
  }
}

class _DepartmentPhonebookSection extends ConsumerWidget {
  const _DepartmentPhonebookSection({required this.unitCode});

  final String unitCode;

  Future<void> _copyPhone(BuildContext context, String phone) async {
    await Clipboard.setData(ClipboardData(text: phone));
    if (!context.mounted) return;
    showThudoToast(context, '已复制电话：$phone');
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final phonebookState = ref.watch(infoDepartmentPhonebookProvider(unitCode));
    final colors = ThudoColors.of(context);

    return phonebookState.when(
      loading: () => const Padding(
        padding: EdgeInsets.all(18),
        child: Center(
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              ThudoActivityIndicator(size: 18),
              SizedBox(width: 10),
              Text('正在查询电话与办公信息…'),
            ],
          ),
        ),
      ),
      error: (error, _) => Padding(
        padding: const EdgeInsets.all(16),
        child: Row(
          children: [
            Expanded(
              child: Text(
                infoPortalFailureMessage(error),
                style: Theme.of(
                  context,
                ).textTheme.bodySmall?.copyWith(color: colors.danger),
              ),
            ),
            const SizedBox(width: 10),
            ThudoButton(
              variant: FButtonVariant.outline,
              size: FButtonSizeVariant.xs,
              onPress: () =>
                  ref.invalidate(infoDepartmentPhonebookProvider(unitCode)),
              child: const Text('重试'),
            ),
          ],
        ),
      ),
      data: (entries) {
        if (entries.isEmpty) {
          return Padding(
            padding: const EdgeInsets.all(16),
            child: Text(
              '该单位暂无公开的办公电话条目。',
              style: Theme.of(
                context,
              ).textTheme.bodySmall?.copyWith(color: colors.muted),
            ),
          );
        }

        return Padding(
          padding: const EdgeInsets.fromLTRB(16, 10, 16, 14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              for (var i = 0; i < entries.length; i++) ...[
                if (i > 0)
                  const Padding(
                    padding: EdgeInsets.symmetric(vertical: 8),
                    child: ThudoDivider(),
                  ),
                _DepartmentPhoneRow(
                  entry: entries[i],
                  onCopyPhone: entries[i].phone.trim().isEmpty
                      ? null
                      : () => _copyPhone(context, entries[i].phone.trim()),
                ),
              ],
            ],
          ),
        );
      },
    );
  }
}

class _DepartmentPhoneRow extends StatelessWidget {
  const _DepartmentPhoneRow({required this.entry, required this.onCopyPhone});

  final DepartmentPhoneEntry entry;
  final VoidCallback? onCopyPhone;

  @override
  Widget build(BuildContext context) {
    final colors = ThudoColors.of(context);
    final phone = entry.phone.trim();
    final location = entry.location?.trim() ?? '';
    final duty = entry.duty?.trim() ?? '';

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            Expanded(
              child: Text(
                entry.officeName.trim().isEmpty
                    ? '办公室'
                    : entry.officeName.trim(),
                style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                  fontWeight: FontWeight.w600,
                  color: colors.ink,
                ),
              ),
            ),
            if (phone.isNotEmpty) ...[
              const SizedBox(width: 8),
              ThudoTappable(
                onTap: onCopyPhone,
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 5,
                  ),
                  decoration: BoxDecoration(
                    color: colors.primarySoft,
                    borderRadius: BorderRadius.circular(999),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        Icons.phone_outlined,
                        size: 14,
                        color: colors.primary,
                      ),
                      const SizedBox(width: 5),
                      Text(
                        phone,
                        style: Theme.of(context).textTheme.labelMedium
                            ?.copyWith(
                              color: colors.primary,
                              fontWeight: FontWeight.w600,
                            ),
                      ),
                      const SizedBox(width: 4),
                      Icon(
                        Icons.copy_rounded,
                        size: 12,
                        color: colors.primary,
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ],
        ),
        if (location.isNotEmpty) ...[
          const SizedBox(height: 5),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(Icons.location_on_outlined, size: 14, color: colors.muted),
              const SizedBox(width: 4),
              Expanded(
                child: Text(
                  location,
                  style: Theme.of(
                    context,
                  ).textTheme.bodySmall?.copyWith(color: colors.muted),
                ),
              ),
            ],
          ),
        ],
        if (duty.isNotEmpty) ...[
          const SizedBox(height: 4),
          Text(
            '职责：$duty',
            style: Theme.of(
              context,
            ).textTheme.bodySmall?.copyWith(color: colors.muted),
          ),
        ],
      ],
    );
  }
}

class _DirectoryStatusCard extends StatelessWidget {
  const _DirectoryStatusCard({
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
    return ThudoSurface(
      padding: const EdgeInsets.all(24),
      child: Column(
        children: [
          if (loading)
            const ThudoActivityIndicator(size: 28)
          else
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

class _DirectoryErrorCard extends StatelessWidget {
  const _DirectoryErrorCard({required this.message, required this.onRetry});

  final String message;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    return ThudoSurface(
      padding: const EdgeInsets.all(22),
      child: Column(
        children: [
          const Icon(Icons.cloud_off_outlined, size: 30),
          const SizedBox(height: 8),
          Text(message, textAlign: TextAlign.center),
          const SizedBox(height: 12),
          ThudoButton(
            variant: FButtonVariant.primary,
            size: FButtonSizeVariant.sm,
            onPress: onRetry,
            prefix: const Icon(Icons.refresh_rounded, size: 16),
            child: const Text('重试'),
          ),
        ],
      ),
    );
  }
}

bool _matchesAppQuery(PortalAppEntry app, String normalizedQuery) {
  if (app.name.toLowerCase().contains(normalizedQuery)) return true;
  if (app.nameEn != null &&
      app.nameEn!.toLowerCase().contains(normalizedQuery)) {
    return true;
  }
  if (app.categoryName != null &&
      app.categoryName!.toLowerCase().contains(normalizedQuery)) {
    return true;
  }
  if (app.subcategoryName != null &&
      app.subcategoryName!.toLowerCase().contains(normalizedQuery)) {
    return true;
  }
  if (app.departmentName != null &&
      app.departmentName!.toLowerCase().contains(normalizedQuery)) {
    return true;
  }
  return false;
}
