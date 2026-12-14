import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:forui/forui.dart';
import 'package:material_ui/material_ui.dart';
import 'package:thukit/info_portal.dart';

import '../../core/core.dart' hide ThudoColors;
import '../../state/thukit_info_portal_controller.dart';
import '../overview/overview_theme.dart';

/// INFO department sub-site portal viewer supporting department code
/// selection/input, department overview header, rotation banner cards,
/// department columns list, and favorite/unfavorite toggle.
class InfoDepartmentPage extends ConsumerStatefulWidget {
  const InfoDepartmentPage({
    super.key,
    this.initialCode,
    this.initialName,
  });

  final String? initialCode;
  final String? initialName;

  @override
  ConsumerState<InfoDepartmentPage> createState() => _InfoDepartmentPageState();
}

class _InfoDepartmentPageState extends ConsumerState<InfoDepartmentPage> {
  late final TextEditingController _codeController;
  String _activeCode = '';
  bool? _favoriteOverride;
  bool _togglingFavorite = false;
  bool _rotationsExpanded = true;

  @override
  void initState() {
    super.initState();
    _activeCode = (widget.initialCode ?? '').trim();
    _codeController = TextEditingController(text: _activeCode);
  }

  @override
  void dispose() {
    _codeController.dispose();
    super.dispose();
  }

  void _selectCode(String rawCode) {
    final code = rawCode.trim();
    if (code.isEmpty) return;
    _codeController.text = code;
    setState(() {
      _activeCode = code;
      _favoriteOverride = null;
    });
  }

  Future<void> _refreshCurrent() async {
    ref.invalidate(infoDepartmentGuideUnitsProvider);
    ref.invalidate(infoDepartmentDirectoryProvider);
    if (_activeCode.isEmpty) return;
    setState(() => _favoriteOverride = null);
    ref.invalidate(infoDepartmentInfoProvider(_activeCode));
    ref.invalidate(infoDepartmentRotationsProvider(_activeCode));
    ref.invalidate(infoDepartmentColumnsProvider(_activeCode));
    ref.invalidate(infoIsDepartmentFavoriteProvider(_activeCode));
    await ref.read(infoDepartmentInfoProvider(_activeCode).future).then<void>(
      (_) {},
      onError: (_) {},
    );
  }

  Future<void> _toggleFavorite(bool currentFavorited) async {
    if (_activeCode.isEmpty || _togglingFavorite) return;
    final desired = !currentFavorited;
    setState(() {
      _togglingFavorite = true;
      _favoriteOverride = desired;
    });
    try {
      final gateway = await ref.read(thuKitInfoPortalProvider.future);
      if (desired) {
        await gateway.addDepartmentFavorite(_activeCode);
      } else {
        await gateway.removeDepartmentFavorite(_activeCode);
      }
      if (!mounted) return;
      ref.invalidate(infoIsDepartmentFavoriteProvider(_activeCode));
      ref.invalidate(infoWorkbenchFavoriteDepartmentsProvider);
      showThudoToast(context, desired ? '已收藏该部门子站' : '已取消收藏该部门子站');
    } on Object catch (error) {
      if (!mounted) return;
      setState(() => _favoriteOverride = currentFavorited);
      showThudoToast(context, infoPortalFailureMessage(error), isError: true);
    } finally {
      if (mounted) {
        setState(() => _togglingFavorite = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = ThudoColors.of(context);
    final unitsAsync = ref.watch(infoDepartmentGuideUnitsProvider);
    final directoryAsync = ref.watch(infoDepartmentDirectoryProvider);
    final userProfile = ref.watch(infoUserProfileProvider).value;
    final units = unitsAsync.value ?? const <DepartmentGuideUnit>[];
    final directory =
        directoryAsync.value ?? const <DepartmentDirectoryEntry>[];
    final mergedUnits = <({String code, String name})>[
      for (final unit in units) (code: unit.code, name: unit.name),
      for (final entry in directory)
        if (!units.any((u) => u.code == entry.code))
          (code: entry.code, name: entry.name),
    ];
    final myUnitCode = userProfile?.unitCode?.trim() ?? '';
    final myUnitName = userProfile?.unitName?.trim() ?? '';
    ({String code, String name})? myUnit;
    if (myUnitCode.isNotEmpty) {
      myUnit =
          mergedUnits.where((u) => u.code == myUnitCode).firstOrNull ??
          (code: myUnitCode, name: myUnitName.isNotEmpty ? myUnitName : myUnitCode);
    } else if (myUnitName.isNotEmpty) {
      myUnit = mergedUnits
          .where((u) => u.name == myUnitName || u.name.contains(myUnitName))
          .firstOrNull;
    }

    return ThudoPageScaffold(
      title: const Text('部门子站'),
      actions: [
        ThudoIconButton(
          tooltip: '刷新',
          onPressed: _refreshCurrent,
          icon: const Icon(Icons.refresh_rounded),
        ),
      ],
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 1440),
          child: RefreshIndicator(
            onRefresh: _refreshCurrent,
            child: ListView(
              physics: const AlwaysScrollableScrollPhysics(),
              padding: const EdgeInsets.fromLTRB(20, 12, 20, 28),
              children: [
              ThudoSurface(
                padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: ThudoTextField(
                            key: const Key('info_department_code_field'),
                            controller: _codeController,
                            hint: '输入部门代码（如 jwc / dwh）或从下方快捷选择',
                            textInputAction: TextInputAction.search,
                            prefixIcon: const Icon(
                              Icons.apartment_rounded,
                              size: 18,
                            ),
                            onSubmitted: _selectCode,
                          ),
                        ),
                        const SizedBox(width: 10),
                        ThudoButton(
                          key: const Key('info_department_load_button'),
                          variant: FButtonVariant.primary,
                          size: FButtonSizeVariant.sm,
                          onPress: () => _selectCode(_codeController.text),
                          child: const Text('查看'),
                        ),
                      ],
                    ),
                    if (myUnit != null || mergedUnits.isNotEmpty) ...[
                      const SizedBox(height: 8),
                      ThudoEqualRow(
                        key: const Key('info_department_unit_chips'),
                        spacing: 6,
                        runSpacing: 6,
                        minItemWidth: 120,
                        maxColumns: 6,
                        children: [
                          if (myUnit != null)
                            ThudoFilterPill(
                              key: const Key('info_department_my_unit_pill'),
                              label: '我的院系 · ${myUnit.name}',
                              icon: Icons.school_outlined,
                              selected: _activeCode == myUnit.code,
                              expand: true,
                              onPressed: () => _selectCode(myUnit!.code),
                            ),
                          for (final unit in mergedUnits.take(36))
                            if (myUnit == null || unit.code != myUnit.code)
                              ThudoFilterPill(
                                key: Key('info_department_unit_${unit.code}'),
                                label: unit.name.isNotEmpty
                                    ? unit.name
                                    : unit.code,
                                selected: _activeCode == unit.code,
                                expand: true,
                                onPressed: () => _selectCode(unit.code),
                              ),
                        ],
                      ),
                    ],
                  ],
                ),
              ),
              const SizedBox(height: 14),
              if (_activeCode.isEmpty)
                const ThudoEmptyStateCard(
                  icon: Icons.apartment_outlined,
                  title: '请选择或输入部门代码',
                  subtitle: '输入部门代码（code / dwh）或点击上方单位标签，即可浏览部门子站概览、轮播与栏目。',
                )
              else
                _buildDepartmentContent(context, colors),
            ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildDepartmentContent(BuildContext context, OverviewColors colors) {
    final infoAsync = ref.watch(infoDepartmentInfoProvider(_activeCode));
    final rotationsAsync = ref.watch(
      infoDepartmentRotationsProvider(_activeCode),
    );
    final isFavAsync = ref.watch(infoIsDepartmentFavoriteProvider(_activeCode));

    final infoMap = infoAsync.value ?? const <String, dynamic>{};
    final dwh = _pickDeptText(infoMap, const ['dwh', 'deptCode', 'code']);
    final effectiveDwh = dwh.isNotEmpty ? dwh : _activeCode;
    final columnsAsync = ref.watch(infoDepartmentColumnsProvider(effectiveDwh));
    final refreshing =
        (infoAsync.isLoading && infoAsync.hasValue) ||
        (columnsAsync.isLoading && columnsAsync.hasValue);

    final favorited = _favoriteOverride ?? (isFavAsync.value ?? false);
    final deptName = _pickDeptText(infoMap, const [
      'dwmc',
      'name',
      'title',
      'mc',
    ]);
    final deptDesc = _pickDeptText(infoMap, const [
      'jj',
      'desc',
      'description',
      'intro',
      'summary',
    ]);
    final deptUrl = _pickDeptText(infoMap, const [
      'url',
      'wz',
      'website',
      'homeUrl',
    ]);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        ThudoFixedProgressSlot(active: refreshing),
        const SizedBox(height: 6),
        // 1. Department Info Header
        infoAsync.when(
          skipLoadingOnRefresh: true,
          skipLoadingOnReload: true,
          loading: () => const ThudoMetricGridSkeleton(
            metricCount: 2,
            listItemCount: 1,
          ),
          error: (error, _) => ThudoSurface(
            padding: const EdgeInsets.all(16),
            child: Row(
              children: [
                Icon(Icons.error_outline_rounded, color: colors.danger),
                const SizedBox(width: 8),
                Expanded(child: Text(infoPortalFailureMessage(error))),
                ThudoButton(
                  variant: FButtonVariant.secondary,
                  size: FButtonSizeVariant.sm,
                  onPress: _refreshCurrent,
                  child: const Text('重试'),
                ),
              ],
            ),
          ),
          data: (_) => ThudoStaleOverlay(
            stale: infoAsync.isLoading,
            child: ThudoSurface(
              key: const Key('info_department_info_header'),
              tone: ThudoSurfaceTone.subtle,
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Icon(
                        Icons.account_balance_rounded,
                        size: 20,
                        color: colors.primary,
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              deptName.isNotEmpty
                                  ? deptName
                                  : (widget.initialName?.isNotEmpty == true
                                        ? widget.initialName!
                                        : '部门 $_activeCode'),
                              style: Theme.of(context).textTheme.titleMedium
                                  ?.copyWith(
                                    fontWeight: FontWeight.w700,
                                    color: colors.ink,
                                  ),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              '部门代码：$_activeCode${effectiveDwh != _activeCode ? ' · 单位号：$effectiveDwh' : ''}',
                              style: Theme.of(context).textTheme.labelSmall
                                  ?.copyWith(color: colors.muted),
                            ),
                          ],
                        ),
                      ),
                      ThudoButton(
                        key: const Key('info_department_favorite_button'),
                        variant: favorited
                            ? FButtonVariant.primary
                            : FButtonVariant.secondary,
                        size: FButtonSizeVariant.sm,
                        loading: _togglingFavorite,
                        onPress: _togglingFavorite
                            ? null
                            : () => unawaited(_toggleFavorite(favorited)),
                        prefix: Icon(
                          favorited
                              ? Icons.star_rounded
                              : Icons.star_border_rounded,
                          size: 16,
                        ),
                        child: Text(favorited ? '已收藏' : '收藏部门'),
                      ),
                    ],
                  ),
                  if (deptDesc.isNotEmpty) ...[
                    const SizedBox(height: 10),
                    Text(
                      deptDesc,
                      style: Theme.of(
                        context,
                      ).textTheme.bodyMedium?.copyWith(color: colors.ink),
                    ),
                  ],
                  if (deptUrl.isNotEmpty) ...[
                    const SizedBox(height: 10),
                    ThudoEqualRow(
                      children: [
                        ThudoButton(
                          variant: FButtonVariant.outline,
                          size: FButtonSizeVariant.sm,
                          mainAxisSize: MainAxisSize.max,
                          onPress: () => unawaited(
                            openAuthenticatedWebView(
                              context,
                              title: deptName.isNotEmpty ? deptName : _activeCode,
                              url: deptUrl,
                              subtitle: 'INFO 部门子站',
                            ),
                          ),
                          prefix: const Icon(
                            Icons.open_in_browser_rounded,
                            size: 15,
                          ),
                          child: const Text('在内置浏览器中打开部门主页'),
                        ),
                      ],
                    ),
                  ],
                ],
              ),
            ),
          ),
        ),
        const SizedBox(height: 14),
        // 2. Rotation Cards
        rotationsAsync.when(
          skipLoadingOnRefresh: true,
          skipLoadingOnReload: true,
          loading: () => const SizedBox.shrink(),
          error: (_, _) => const SizedBox.shrink(),
          data: (rotations) {
            if (rotations.isEmpty) return const SizedBox.shrink();
            return Column(
              key: const Key('info_department_rotations_section'),
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                InkWell(
                  borderRadius: BorderRadius.circular(8),
                  onTap: () =>
                      setState(() => _rotationsExpanded = !_rotationsExpanded),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: 4),
                    child: Row(
                      children: [
                        Expanded(
                          child: Text(
                            '部门轮播（${rotations.length}）',
                            style: Theme.of(context).textTheme.titleSmall
                                ?.copyWith(
                                  fontWeight: FontWeight.w700,
                                  color: colors.ink,
                                ),
                          ),
                        ),
                        ThudoExpandChevron(
                          expanded: _rotationsExpanded,
                          size: 18,
                          color: colors.muted,
                        ),
                      ],
                    ),
                  ),
                ),
                ThudoCollapsibleSection(
                  expanded: _rotationsExpanded,
                  child: Padding(
                    padding: const EdgeInsets.only(top: 6),
                    child: SizedBox(
                      height: 92,
                      child: ListView.separated(
                        scrollDirection: Axis.horizontal,
                        itemCount: rotations.length,
                        separatorBuilder: (_, _) => const SizedBox(width: 10),
                        itemBuilder: (context, index) {
                          final item = rotations[index];
                          final title = _pickDeptText(item, const [
                            'bt',
                            'title',
                            'name',
                            'mc',
                          ]);
                          final subtitle = _pickDeptText(item, const [
                            'subtitle',
                            'desc',
                            'fbsj',
                            'date',
                          ]);
                          final url = _pickDeptText(item, const [
                            'url',
                            'link',
                            'href',
                          ]);
                          return ConstrainedBox(
                            constraints: const BoxConstraints(
                              minWidth: 220,
                              maxWidth: 320,
                            ),
                            child: InkWell(
                              borderRadius: BorderRadius.circular(12),
                              onTap: url.isEmpty
                                  ? null
                                  : () => unawaited(
                                      openAuthenticatedWebView(
                                        context,
                                        title: title.isNotEmpty
                                            ? title
                                            : '部门轮播',
                                        url: url,
                                        subtitle: 'INFO 部门子站',
                                      ),
                                    ),
                              child: ThudoSurface(
                                tone: ThudoSurfaceTone.raised,
                                padding: const EdgeInsets.all(12),
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  mainAxisAlignment: MainAxisAlignment.center,
                                  children: [
                                    Text(
                                      title.isNotEmpty
                                          ? title
                                          : '轮播卡片 ${index + 1}',
                                      maxLines: 2,
                                      overflow: TextOverflow.ellipsis,
                                      style: Theme.of(context)
                                          .textTheme
                                          .titleSmall
                                          ?.copyWith(
                                            fontWeight: FontWeight.w600,
                                          ),
                                    ),
                                    if (subtitle.isNotEmpty) ...[
                                      const SizedBox(height: 4),
                                      Text(
                                        subtitle,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: Theme.of(context)
                                            .textTheme
                                            .bodySmall
                                            ?.copyWith(color: colors.muted),
                                      ),
                                    ],
                                  ],
                                ),
                              ),
                            ),
                          );
                        },
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 14),
              ],
            );
          },
        ),
        // 3. Department Columns List
        columnsAsync.when(
          skipLoadingOnRefresh: true,
          skipLoadingOnReload: true,
          loading: () => const ThudoListSkeleton(itemCount: 4, dense: true),
          error: (error, _) => ThudoSurface(
            padding: const EdgeInsets.all(16),
            child: Text(infoPortalFailureMessage(error)),
          ),
          data: (columns) {
            if (columns.isEmpty) {
              return const ThudoEmptyStateCard(
                icon: Icons.view_list_outlined,
                title: '暂无部门栏目信息',
                subtitle: '当前部门子站未返回新闻或服务栏目数据。',
                compact: true,
              );
            }
            return ThudoStaleOverlay(
              stale: columnsAsync.isLoading,
              child: Column(
                key: const Key('info_department_columns_section'),
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                Text(
                  '部门栏目（${columns.length}）',
                  style: Theme.of(context).textTheme.titleSmall?.copyWith(
                    fontWeight: FontWeight.w700,
                    color: colors.ink,
                  ),
                ),
                const SizedBox(height: 8),
                for (var i = 0; i < columns.length; i++) ...[
                  Builder(
                    builder: (context) {
                      final col = columns[i];
                      final name = _pickDeptText(col, const [
                        'lmmc',
                        'name',
                        'title',
                        'mc',
                      ]);
                      final code = _pickDeptText(col, const [
                        'lmid',
                        'id',
                        'code',
                      ]);
                      final url = _pickDeptText(col, const [
                        'url',
                        'link',
                        'href',
                      ]);
                      return Padding(
                        padding: const EdgeInsets.only(bottom: 8),
                        child: InkWell(
                          borderRadius: BorderRadius.circular(12),
                          onTap: url.isEmpty
                              ? null
                              : () => unawaited(
                                  openAuthenticatedWebView(
                                    context,
                                    title: name.isNotEmpty ? name : '部门栏目',
                                    url: url,
                                    subtitle: 'INFO 部门栏目',
                                  ),
                                ),
                          child: ThudoSurface(
                            tone: ThudoSurfaceTone.raised,
                            padding: const EdgeInsets.symmetric(
                              horizontal: 14,
                              vertical: 12,
                            ),
                            child: Row(
                              children: [
                                Icon(
                                  Icons.folder_open_rounded,
                                  size: 18,
                                  color: colors.primary,
                                ),
                                const SizedBox(width: 10),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        name.isNotEmpty
                                            ? name
                                            : '栏目 ${i + 1}',
                                        style: Theme.of(context)
                                            .textTheme
                                            .titleSmall
                                            ?.copyWith(
                                              fontWeight: FontWeight.w600,
                                            ),
                                      ),
                                      if (code.isNotEmpty)
                                        Text(
                                          'ID: $code',
                                          style: Theme.of(context)
                                              .textTheme
                                              .labelSmall
                                              ?.copyWith(color: colors.muted),
                                        ),
                                    ],
                                  ),
                                ),
                                if (url.isNotEmpty)
                                  Icon(
                                    Icons.open_in_new_rounded,
                                    size: 16,
                                    color: colors.muted,
                                  ),
                              ],
                            ),
                          ),
                        ),
                      );
                    },
                  ),
                ],
              ],
            ),
            );
          },
        ),
      ],
    );
  }
}

String _pickDeptText(Map<String, dynamic> map, List<String> keys) {
  for (final key in keys) {
    final value = map[key];
    if (value is String && value.trim().isNotEmpty) {
      return value.trim();
    }
    if (value is num) {
      return value.toString();
    }
  }
  return '';
}
