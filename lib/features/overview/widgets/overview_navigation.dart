import 'package:flutter/material.dart';
import 'package:forui/forui.dart';
import 'package:shuimuli/core/app_brand.dart';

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
  });

  final int selectedIndex;
  final String? accountLabel;
  final ValueChanged<int> onSelected;

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: BoxDecoration(
        color: ShuimuliColors.of(context).surface,
        border: Border(
          right: BorderSide(color: ShuimuliColors.of(context).border),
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
                _ProfileTile(accountLabel: accountLabel),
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
        for (final destination in overviewDestinations)
          FBottomNavigationBarItem(
            icon: Icon(destination.icon),
            label: Text(destination.label),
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
        Container(
          width: 38,
          height: 38,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(13),
            gradient: LinearGradient(
              colors: [
                Theme.of(context).colorScheme.primaryContainer,
                Theme.of(context).colorScheme.secondaryContainer,
              ],
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
            ),
          ),
          alignment: Alignment.center,
          child: Text(
            AppBrand.monogram,
            style: TextStyle(
              color: Theme.of(context).colorScheme.onPrimaryContainer,
              fontSize: 19,
              fontWeight: FontWeight.w800,
            ),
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
    final foreground = selected
        ? ShuimuliColors.of(context).primary
        : ShuimuliColors.of(context).muted;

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
        child: Material(
          color: Colors.transparent,
          child: InkWell(
            onTap: onTap,
            borderRadius: BorderRadius.circular(14),
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 180),
              padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 12),
              decoration: BoxDecoration(
                color: selected
                    ? ShuimuliColors.of(context).primarySoft
                    : Colors.transparent,
                borderRadius: BorderRadius.circular(14),
              ),
              child: Row(
                children: [
                  Icon(
                    selected ? destination.selectedIcon : destination.icon,
                    color: foreground,
                    size: 20,
                  ),
                  const SizedBox(width: 12),
                  Text(
                    destination.label,
                    style: Theme.of(
                      context,
                    ).textTheme.titleMedium?.copyWith(color: foreground),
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
  const _ProfileTile({this.accountLabel});

  final String? accountLabel;

  @override
  Widget build(BuildContext context) {
    return ShuimuliSurface(
      tone: ShuimuliSurfaceTone.subtle,
      radius: ShuimuliMetrics.controlRadius,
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
                  accountLabel?.trim().isNotEmpty == true
                      ? accountLabel!.trim()
                      : '统一认证账户',
                  style: Theme.of(context).textTheme.labelMedium,
                ),
              ],
            ),
          ),
          Icon(
            Icons.more_horiz,
            color: ShuimuliColors.of(context).muted,
            size: 19,
          ),
        ],
      ),
    );
  }
}
