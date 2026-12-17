import 'package:thudo/core/core.dart';
import 'package:material_ui/material_ui.dart';
import 'package:forui/forui.dart';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../state/student_capabilities_controller.dart';
import '../peer_service_registry.dart';
import '../service_models.dart';
import 'service_card.dart';

enum ExtraServiceDestination {
  sportsAvailability,
  sportsMyRecords,
  financeGraduateIncome,
  financeBankLedger,
  financeInvoices,
  academicProgram,
  academicPhysicalExam,
  academicAssessment,
  academicCourseScore,
  campusReserves,
  campusLibraryRooms,
  campusWater,
}

@immutable
class ExtraServiceEntry {
  const ExtraServiceEntry({
    required this.destination,
    required this.title,
    required this.subtitle,
    required this.icon,
    required this.category,
    required this.keywords,
  });

  final ExtraServiceDestination destination;
  final String title;
  final String subtitle;
  final IconData icon;
  final ServiceCategory category;
  final List<String> keywords;

  bool matchesQuery(String normalizedQuery) {
    if (normalizedQuery.isEmpty) return true;
    if (title.toLowerCase().contains(normalizedQuery)) return true;
    if (subtitle.toLowerCase().contains(normalizedQuery)) return true;
    return keywords.any(
      (keyword) => keyword.toLowerCase().contains(normalizedQuery),
    );
  }
}

const List<ExtraServiceEntry> allExtraServiceEntries = [
  ExtraServiceEntry(
    destination: ExtraServiceDestination.sportsAvailability,
    title: '体育场馆余量',
    subtitle: '查询场馆空闲时段与快速预约',
    icon: Icons.sports_tennis_outlined,
    category: ServiceCategory.campus,
    keywords: ['体育', '场馆', '预约', '余量', '羽毛球', '游泳', '网球', 'sports'],
  ),
  ExtraServiceEntry(
    destination: ExtraServiceDestination.sportsMyRecords,
    title: '我的体育预约',
    subtitle: '查看已预约场馆与核销记录',
    icon: Icons.event_available_outlined,
    category: ServiceCategory.campus,
    keywords: ['体育', '预约记录', '我的预约', '场馆', '核销', 'sports'],
  ),
  ExtraServiceEntry(
    destination: ExtraServiceDestination.financeGraduateIncome,
    title: '研究生补助',
    subtitle: '查询助研助教与奖助发放明细',
    icon: Icons.payments_outlined,
    category: ServiceCategory.administration,
    keywords: ['财务', '补助', '奖学金', '助研', '助教', '收入', 'finance', 'income'],
  ),
  ExtraServiceEntry(
    destination: ExtraServiceDestination.financeBankLedger,
    title: '银行缴费流水',
    subtitle: '核对学费、住宿费与银行入账记录',
    icon: Icons.account_balance_wallet_outlined,
    category: ServiceCategory.administration,
    keywords: ['财务', '银行', '流水', '缴费', '学费', '住宿费', 'ledger', 'finance'],
  ),
  ExtraServiceEntry(
    destination: ExtraServiceDestination.financeInvoices,
    title: '电子发票',
    subtitle: '查看并下载校园缴费电子票据',
    icon: Icons.receipt_long_outlined,
    category: ServiceCategory.administration,
    keywords: ['财务', '发票', '电子票据', '报销', '收据', 'invoice', 'finance'],
  ),
  ExtraServiceEntry(
    destination: ExtraServiceDestination.academicProgram,
    title: '培养方案',
    subtitle: '核对学分结构与专业修读进度',
    icon: Icons.account_tree_outlined,
    category: ServiceCategory.academics,
    keywords: ['学业', '培养方案', '学分', '毕业要求', '修读', 'program', 'curriculum'],
  ),
  ExtraServiceEntry(
    destination: ExtraServiceDestination.academicPhysicalExam,
    title: '体测成绩',
    subtitle: '查看历年体质健康测试记录',
    icon: Icons.directions_run_outlined,
    category: ServiceCategory.academics,
    keywords: ['体测', '体育测试', '体质', '成绩', '长跑', 'physical', 'pe'],
  ),
  ExtraServiceEntry(
    destination: ExtraServiceDestination.academicAssessment,
    title: '课程评教',
    subtitle: '查看本学期教学评估与待评课程',
    icon: Icons.rate_review_outlined,
    category: ServiceCategory.academics,
    keywords: ['评教', '教学评估', '课程评价', '问卷', 'assessment', 'evaluation'],
  ),
  ExtraServiceEntry(
    destination: ExtraServiceDestination.academicCourseScore,
    title: '课程成绩',
    subtitle: '查询各学期课程绩点与明细成绩',
    icon: Icons.school_outlined,
    category: ServiceCategory.academics,
    keywords: ['成绩', '绩点', 'gpa', '课程', '学分绩', 'score', 'grade'],
  ),
  ExtraServiceEntry(
    destination: ExtraServiceDestination.campusReserves,
    title: '教参检索',
    subtitle: '检索课程指定教材与电子教参',
    icon: Icons.menu_book_outlined,
    category: ServiceCategory.library,
    keywords: ['教参', '教材', '参考书', '馆藏', '图书馆', 'reserves', 'textbook'],
  ),
  ExtraServiceEntry(
    destination: ExtraServiceDestination.campusLibraryRooms,
    title: '图书馆研讨间',
    subtitle: '查询并预约小组研讨间与讨论室',
    icon: Icons.meeting_room_outlined,
    category: ServiceCategory.library,
    keywords: ['图书馆', '研讨间', '讨论室', '预约', '自习', 'library', 'room'],
  ),
  ExtraServiceEntry(
    destination: ExtraServiceDestination.campusWater,
    title: '宿舍订水',
    subtitle: '查看饮用水余量与宿舍送水订单',
    icon: Icons.water_drop_outlined,
    category: ServiceCategory.life,
    keywords: ['订水', '桶装水', '饮用水', '宿舍', '送水', '生活', 'water'],
  ),
];

class UnifiedExtraServicesSection extends StatelessWidget {
  const UnifiedExtraServicesSection({
    super.key,
    this.selectedCategory,
    this.searchQuery = '',
    required this.onOpen,
  });

  final ServiceCategory? selectedCategory;
  final String searchQuery;
  final ValueChanged<ExtraServiceDestination> onOpen;

  List<ExtraServiceEntry> _filteredEntries() {
    final normalizedQuery = searchQuery.trim().toLowerCase();
    return allExtraServiceEntries.where((entry) {
      if (selectedCategory != null && entry.category != selectedCategory) {
        return false;
      }
      return entry.matchesQuery(normalizedQuery);
    }).toList(growable: false);
  }

  @override
  Widget build(BuildContext context) {
    final entries = _filteredEntries();
    if (entries.isEmpty) {
      return const SizedBox.shrink();
    }

    final theme = Theme.of(context);
    final colors = theme.colorScheme;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        Row(
          children: [
            Text(
              '扩展直达',
              style: theme.textTheme.titleSmall?.copyWith(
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
        const SizedBox(height: ThudoSpacing.sm),
        ThudoCardGrid(
          minCardWidth: 240,
          gap: ThudoSpacing.sm,
          equalHeights: true,
          children: [
            for (final entry in entries)
              _ExtraServiceTile(
                key: ValueKey(entry.destination),
                entry: entry,
                onTap: () => onOpen(entry.destination),
              ),
          ],
        ),
      ],
    );
  }
}

class _ExtraServiceTile extends StatelessWidget {
  const _ExtraServiceTile({
    super.key,
    required this.entry,
    required this.onTap,
  });

  final ExtraServiceEntry entry;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final accent = serviceCategoryAccent(context, entry.category);

    return Semantics(
      container: true,
      button: true,
      label: entry.title,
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
              child: Icon(entry.icon, size: 18, color: accent),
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
              size: 18,
              color: colors.onSurfaceVariant.withValues(alpha: 0.7),
            ),
          ],
        ),
      ),
    );
  }
}


/// Categorized, searchable Tsinghua Info Portal quick-launch section backed by
/// verified [CampusWebViewRegistry] destinations.
///
/// Every shortcut opens directly in the full-page authenticated WebView via
/// [openInfoPortalService] (`openAuthenticatedWebView`).
class InfoPortalServicesSection extends StatefulWidget {
  const InfoPortalServicesSection({
    super.key,
    this.searchQuery = '',
    this.initialGroup = InfoPortalGroup.academics,
    this.onGroupChanged,
    this.onOpen,
  });

  final String searchQuery;
  final InfoPortalGroup? initialGroup;
  final ValueChanged<InfoPortalGroup?>? onGroupChanged;
  final ValueChanged<InfoPortalServiceSpec>? onOpen;

  @override
  State<InfoPortalServicesSection> createState() =>
      _InfoPortalServicesSectionState();
}

class _InfoPortalServicesSectionState extends State<InfoPortalServicesSection> {
  late InfoPortalGroup? _selectedGroup = widget.initialGroup;
  InfoPortalGroup? _searchScopedGroup;
  bool _hasExplicitSearchGroup = false;

  @override
  void didUpdateWidget(covariant InfoPortalServicesSection oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.initialGroup != widget.initialGroup) {
      _selectedGroup = widget.initialGroup;
    }
    final oldTrimmed = oldWidget.searchQuery.trim();
    final newTrimmed = widget.searchQuery.trim();
    if (oldTrimmed != newTrimmed && newTrimmed.isEmpty) {
      _hasExplicitSearchGroup = false;
      _searchScopedGroup = null;
    }
  }

  InfoPortalGroup? get _effectiveGroup {
    if (widget.searchQuery.trim().isNotEmpty) {
      return _hasExplicitSearchGroup ? _searchScopedGroup : null;
    }
    return _selectedGroup;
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
    widget.onGroupChanged?.call(group);
  }

  bool _isCapabilityAllowed(WidgetRef? ref, String? capabilityId) {
    if (ref == null || capabilityId == null || capabilityId.isEmpty) {
      return true;
    }
    return ref.watch(featureAvailabilityProvider(capabilityId)).available;
  }

  List<InfoPortalServiceSpec> _filteredEntries(WidgetRef? ref) {
    final normalizedQuery = widget.searchQuery.trim().toLowerCase();
    final activeGroup = _effectiveGroup;
    return allInfoPortalServices
        .where((spec) {
          if (!_isCapabilityAllowed(ref, spec.capabilityId)) {
            return false;
          }
          if (activeGroup != null && spec.group != activeGroup) {
            return false;
          }
          return spec.matchesQuery(normalizedQuery);
        })
        .toList(growable: false);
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
    if (context.findAncestorWidgetOfExactType<UncontrolledProviderScope>() !=
        null) {
      return Consumer(
        builder: (context, ref, _) => _buildPortalSection(context, ref),
      );
    }
    return _buildPortalSection(context, null);
  }

  Widget _buildPortalSection(BuildContext context, WidgetRef? ref) {
    final normalizedQuery = widget.searchQuery.trim().toLowerCase();
    final availablePortalServices = allInfoPortalServices
        .where((spec) => _isCapabilityAllowed(ref, spec.capabilityId))
        .toList(growable: false);
    final allMatchingQuery = normalizedQuery.isEmpty
        ? availablePortalServices
        : availablePortalServices
              .where((spec) => spec.matchesQuery(normalizedQuery))
              .toList(growable: false);
    if (allMatchingQuery.isEmpty) {
      return const SizedBox.shrink();
    }

    final entries = _filteredEntries(ref);
    final activeGroup = _effectiveGroup;
    final theme = Theme.of(context);
    final colors = theme.colorScheme;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        Row(
          children: [
            Icon(
              Icons.public_rounded,
              size: 18,
              color: colors.primary,
            ),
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
        const SizedBox(height: ThudoSpacing.md),
        ThudoEqualRow(
          spacing: 8,
          runSpacing: 8,
          minItemWidth: 112,
          children: [
            _PortalGroupChip(
              key: const ValueKey<String>('portal-group-all'),
              label: '全部',
              icon: Icons.apps_rounded,
              selected: activeGroup == null,
              onPressed: () => _selectGroup(null),
            ),
            for (final group in InfoPortalGroup.values)
              _PortalGroupChip(
                key: ValueKey<String>('portal-group-${group.name}'),
                label: group.label,
                icon: group.icon,
                selected: activeGroup == group,
                onPressed: () => _selectGroup(group),
              ),
          ],
        ),
        const SizedBox(height: ThudoSpacing.md),
        ThudoAnimatedSwitcher(
          child: entries.isEmpty
              ? KeyedSubtree(
                  key: const ValueKey<String>('portal-services-empty'),
                  child: ThudoSurface(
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
                  ),
                )
              : KeyedSubtree(
                  key: ValueKey<String>(
                    'portal-services-${activeGroup?.name ?? 'all'}-${entries.length}',
                  ),
                  child: ThudoCardGrid(
                    minCardWidth: 230,
                    gap: ThudoSpacing.sm,
                    equalHeights: true,
                    children: [
                      for (final spec in entries)
                        _InfoPortalServiceTile(
                          key: ValueKey<String>(
                            'portal-service-${spec.destinationId}',
                          ),
                          spec: spec,
                          onTap: () => _handleOpen(spec),
                        ),
                    ],
                  ),
                ),
        ),
      ],
    );
  }
}

class _PortalGroupChip extends StatelessWidget {
  const _PortalGroupChip({
    super.key,
    required this.label,
    required this.icon,
    required this.selected,
    required this.onPressed,
  });

  final String label;
  final IconData icon;
  final bool selected;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    return ThudoButton(
      variant: selected ? FButtonVariant.primary : FButtonVariant.outline,
      size: FButtonSizeVariant.sm,
      mainAxisSize: MainAxisSize.max,
      selected: selected,
      onPress: onPressed,
      prefix: Icon(icon, size: 16),
      child: Text(
        label,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
      ),
    );
  }
}

class _InfoPortalServiceTile extends StatelessWidget {
  const _InfoPortalServiceTile({
    super.key,
    required this.spec,
    required this.onTap,
  });

  final InfoPortalServiceSpec spec;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final accent = serviceCategoryAccent(context, spec.group.accentCategory);

    return Semantics(
      container: true,
      button: true,
      label: spec.title,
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
                  Text(
                    spec.title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.titleSmall?.copyWith(
                      fontWeight: FontWeight.w600,
                    ),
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
