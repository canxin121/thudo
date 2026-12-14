import 'package:material_ui/material_ui.dart';
import 'package:forui/forui.dart';
import 'package:thudo/core/app_brand.dart';
import 'package:thudo/core/core.dart' show ThudoMotion, ThudoTappable;

import '../overview_theme.dart';
import 'overview_components.dart';

class OverviewDestination {
  const OverviewDestination({
    required this.label,
    required this.icon,
    required this.selectedIcon,
  });

  final String label;
  final IconData icon;
  final IconData selectedIcon;
}

const overviewDestinations = <OverviewDestination>[
  OverviewDestination(
    label: '概览',
    icon: Icons.space_dashboard_outlined,
    selectedIcon: Icons.space_dashboard,
  ),
  OverviewDestination(
    label: '课表',
    icon: Icons.calendar_month_outlined,
    selectedIcon: Icons.calendar_month,
  ),
  OverviewDestination(
    label: '课程',
    icon: Icons.auto_stories_outlined,
    selectedIcon: Icons.auto_stories,
  ),
  OverviewDestination(
    label: '服务',
    icon: Icons.widgets_outlined,
    selectedIcon: Icons.widgets,
  ),
  OverviewDestination(
    label: '设置',
    icon: Icons.settings_outlined,
    selectedIcon: Icons.settings,
  ),
];

class OverviewSidebar extends StatelessWidget {
  const OverviewSidebar({
    super.key,
    required this.selectedIndex,
    this.accountLabel,
    required this.onSelected,
    this.onProfileTap,
  });

  final int selectedIndex;
  final String? accountLabel;
  final ValueChanged<int> onSelected;
  final VoidCallback? onProfileTap;

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: BoxDecoration(
        color: ThudoColors.of(context).surface,
        border: Border(
          right: BorderSide(color: ThudoColors.of(context).border),
        ),
      ),
      child: SizedBox(
        width: 244,
        child: SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(18, 24, 18, 18),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const _BrandMark(),
                const SizedBox(height: 34),
                Expanded(
                  child: FocusTraversalGroup(
                    child: ListView.separated(
                      padding: EdgeInsets.zero,
                      itemCount: overviewDestinations.length,
                      separatorBuilder: (_, index) {
                        return index == 3
                            ? const SizedBox(height: 18)
                            : const SizedBox(height: 4);
                      },
                      itemBuilder: (context, index) {
                        return _SidebarDestination(
                          destination: overviewDestinations[index],
                          selected: index == selectedIndex,
                          onTap: () => onSelected(index),
                        );
                      },
                    ),
                  ),
                ),
                const SizedBox(height: 18),
                _ProfileTile(
                  accountLabel: accountLabel,
                  onTap: onProfileTap,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class OverviewNavigationRail extends StatelessWidget {
  const OverviewNavigationRail({
    super.key,
    required this.selectedIndex,
    this.accountLabel,
    required this.onSelected,
    this.onProfileTap,
  });

  final int selectedIndex;
  final String? accountLabel;
  final ValueChanged<int> onSelected;
  final VoidCallback? onProfileTap;

  @override
  Widget build(BuildContext context) {
    final colors = ThudoColors.of(context);
    final scheme = Theme.of(context).colorScheme;
    return DecoratedBox(
      decoration: BoxDecoration(
        color: colors.surface,
        border: Border(right: BorderSide(color: colors.border)),
      ),
      child: SizedBox(
        width: 76,
        child: SafeArea(
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 18),
            child: Column(
              children: [
                ClipRRect(
                  borderRadius: BorderRadius.circular(11),
                  child: Image.asset(
                    AppBrand.iconAsset,
                    width: 36,
                    height: 36,
                    fit: BoxFit.cover,
                    filterQuality: FilterQuality.medium,
                  ),
                ),
                const SizedBox(height: 24),
                Expanded(
                  child: FocusTraversalGroup(
                    child: ListView.separated(
                      padding: EdgeInsets.zero,
                      itemCount: overviewDestinations.length,
                      separatorBuilder: (_, index) =>
                          SizedBox(height: index == 3 ? 16 : 6),
                      itemBuilder: (context, index) {
                        final destination = overviewDestinations[index];
                        final selected = index == selectedIndex;
                        final foreground = selected
                            ? colors.primary
                            : colors.muted;
                        return Semantics(
                          container: true,
                          button: true,
                          enabled: true,
                          focusable: true,
                          selected: selected,
                          label: destination.label,
                          hint: '切换到${destination.label}',
                          onTap: () => onSelected(index),
                          child: ExcludeSemantics(
                            child: Tooltip(
                              message: destination.label,
                              child: ClipRRect(
                                borderRadius: BorderRadius.circular(12),
                                child: ThudoTappable(
                                  onTap: () => onSelected(index),
                                  child: AnimatedContainer(
                                    duration: ThudoMotion.durationOf(
                                      context,
                                      ThudoMotion.normal,
                                    ),
                                    curve: ThudoMotion.standard,
                                    padding: const EdgeInsets.symmetric(
                                      vertical: 9,
                                      horizontal: 4,
                                    ),
                                    decoration: BoxDecoration(
                                      color: selected
                                          ? colors.primarySoft
                                          : Colors.transparent,
                                      borderRadius: BorderRadius.circular(12),
                                    ),
                                    child: Stack(
                                      alignment: Alignment.center,
                                      children: [
                                        Positioned(
                                          left: 0,
                                          child: AnimatedContainer(
                                            duration: ThudoMotion.durationOf(
                                              context,
                                              ThudoMotion.normal,
                                            ),
                                            curve: ThudoMotion.standard,
                                            width: 3,
                                            height: selected ? 18 : 0,
                                            decoration: BoxDecoration(
                                              color: selected
                                                  ? colors.primary
                                                  : Colors.transparent,
                                              borderRadius:
                                                  BorderRadius.circular(999),
                                            ),
                                          ),
                                        ),
                                        Column(
                                          mainAxisSize: MainAxisSize.min,
                                          children: [
                                            AnimatedSwitcher(
                                              duration: ThudoMotion.durationOf(
                                                context,
                                                ThudoMotion.fast,
                                              ),
                                              switchInCurve:
                                                  ThudoMotion.standard,
                                              switchOutCurve:
                                                  Curves.easeInCubic,
                                              child: Icon(
                                                selected
                                                    ? destination.selectedIcon
                                                    : destination.icon,
                                                key: ValueKey(selected),
                                                color: foreground,
                                                size: 20,
                                              ),
                                            ),
                                            const SizedBox(height: 3),
                                            AnimatedDefaultTextStyle(
                                              duration: ThudoMotion.durationOf(
                                                context,
                                                ThudoMotion.fast,
                                              ),
                                              curve: ThudoMotion.standard,
                                              style:
                                                  (Theme.of(
                                                            context,
                                                          ).textTheme.labelSmall ??
                                                          const TextStyle())
                                                      .copyWith(
                                                        color: foreground,
                                                        fontWeight: selected
                                                            ? FontWeight.w600
                                                            : FontWeight.w500,
                                                      ),
                                              child: Text(
                                                destination.label,
                                                maxLines: 1,
                                                overflow: TextOverflow.ellipsis,
                                              ),
                                            ),
                                          ],
                                        ),
                                      ],
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          ),
                        );
                      },
                    ),
                  ),
                ),
                const SizedBox(height: 12),
                Tooltip(
                  message: accountLabel?.trim().isNotEmpty == true
                      ? accountLabel!.trim()
                      : '我的空间',
                  child: ClipOval(
                    child: ThudoTappable(
                      onTap: onProfileTap,
                      child: CircleAvatar(
                        radius: 18,
                        backgroundColor: scheme.primaryContainer,
                        child: Text(
                          AppBrand.monogram,
                          style: TextStyle(
                            color: scheme.onPrimaryContainer,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class OverviewBottomNavigation extends StatelessWidget {
  const OverviewBottomNavigation({
    super.key,
    required this.selectedIndex,
    required this.onSelected,
  });

  final int selectedIndex;
  final ValueChanged<int> onSelected;

  @override
  Widget build(BuildContext context) {
    final effectiveIndex =
        selectedIndex >= 0 && selectedIndex < overviewDestinations.length
        ? selectedIndex
        : 0;

    return FBottomNavigationBar(
      safeAreaBottom: true,
      index: effectiveIndex,
      onChange: onSelected,
      children: [
        for (var i = 0; i < overviewDestinations.length; i++)
          FBottomNavigationBarItem(
            icon: Icon(
              i == effectiveIndex
                  ? overviewDestinations[i].selectedIcon
                  : overviewDestinations[i].icon,
            ),
            label: Text(overviewDestinations[i].label),
          ),
      ],
    );
  }
}

class _BrandMark extends StatelessWidget {
  const _BrandMark();

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        ClipRRect(
          borderRadius: BorderRadius.circular(11),
          child: Image.asset(
            AppBrand.iconAsset,
            width: 38,
            height: 38,
            fit: BoxFit.cover,
            filterQuality: FilterQuality.medium,
          ),
        ),
        const SizedBox(width: 11),
        Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(AppBrand.name, style: Theme.of(context).textTheme.titleLarge),
            Text(
              AppBrand.tagline,
              style: Theme.of(context).textTheme.labelMedium,
            ),
          ],
        ),
      ],
    );
  }
}

class _SidebarDestination extends StatelessWidget {
  const _SidebarDestination({
    required this.destination,
    required this.selected,
    required this.onTap,
  });

  final OverviewDestination destination;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colors = ThudoColors.of(context);
    final foreground = selected ? colors.primary : colors.muted;

    return Semantics(
      container: true,
      button: true,
      enabled: true,
      focusable: true,
      selected: selected,
      label: destination.label,
      hint: '切换到${destination.label}',
      onTap: onTap,
      child: ExcludeSemantics(
        child: ClipRRect(
          borderRadius: BorderRadius.circular(14),
          child: ThudoTappable(
            onTap: onTap,
            child: AnimatedContainer(
              duration: ThudoMotion.durationOf(context, ThudoMotion.normal),
              curve: ThudoMotion.standard,
              padding: const EdgeInsets.fromLTRB(6, 12, 13, 12),
              decoration: BoxDecoration(
                color: selected ? colors.primarySoft : Colors.transparent,
                borderRadius: BorderRadius.circular(14),
              ),
              child: Row(
                children: [
                  AnimatedContainer(
                    duration: ThudoMotion.durationOf(
                      context,
                      ThudoMotion.normal,
                    ),
                    curve: ThudoMotion.standard,
                    width: 3,
                    height: selected ? 18 : 0,
                    decoration: BoxDecoration(
                      color: selected ? colors.primary : Colors.transparent,
                      borderRadius: BorderRadius.circular(999),
                    ),
                  ),
                  const SizedBox(width: 8),
                  AnimatedSwitcher(
                    duration: ThudoMotion.durationOf(context, ThudoMotion.fast),
                    switchInCurve: ThudoMotion.standard,
                    switchOutCurve: Curves.easeInCubic,
                    child: Icon(
                      selected ? destination.selectedIcon : destination.icon,
                      key: ValueKey(selected),
                      color: foreground,
                      size: 20,
                    ),
                  ),
                  const SizedBox(width: 12),
                  AnimatedDefaultTextStyle(
                    duration: ThudoMotion.durationOf(context, ThudoMotion.fast),
                    curve: ThudoMotion.standard,
                    style:
                        (Theme.of(context).textTheme.titleMedium ??
                                const TextStyle())
                            .copyWith(
                              color: foreground,
                              fontWeight: selected
                                  ? FontWeight.w600
                                  : FontWeight.w500,
                            ),
                    child: Text(destination.label),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _ProfileTile extends StatelessWidget {
  const _ProfileTile({this.accountLabel, this.onTap});

  final String? accountLabel;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final label = accountLabel?.trim().isNotEmpty == true
        ? accountLabel!.trim()
        : '统一认证账户';
    return Semantics(
      container: true,
      button: onTap != null,
      label: '我的空间，$label',
      child: ThudoSurface(
        tone: ThudoSurfaceTone.subtle,
        radius: ThudoMetrics.controlRadius,
        onTap: onTap,
        padding: const EdgeInsets.all(11),
        child: Row(
          children: [
            CircleAvatar(
              radius: 18,
              backgroundColor: Theme.of(context).colorScheme.primaryContainer,
              child: Text(
                AppBrand.monogram,
                style: TextStyle(
                  color: Theme.of(context).colorScheme.onPrimaryContainer,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('我的空间', style: Theme.of(context).textTheme.labelLarge),
                  Text(
                    label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: Theme.of(context).textTheme.labelMedium,
                  ),
                ],
              ),
            ),
            if (onTap != null)
              Icon(
                Icons.chevron_right_rounded,
                color: ThudoColors.of(context).muted,
                size: 19,
              ),
          ],
        ),
      ),
    );
  }
}
