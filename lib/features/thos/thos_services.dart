import 'package:forui/forui.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../core/core.dart';
import '../../data/campus_clock.dart';
import '../../data/campus_runtime.dart';
import '../../state/thos_controller.dart';

class ThosServicesPage extends ConsumerStatefulWidget {
  const ThosServicesPage({super.key});

  @override
  ConsumerState<ThosServicesPage> createState() => _ThosServicesPageState();
}

class _ThosServicesPageState extends ConsumerState<ThosServicesPage> {
  final _search = TextEditingController();
  String _query = '';
  bool _onlyOpen = false;

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final value = ref.watch(thosServicesProvider);
    return ThudoPageScaffold(
      title: const Text('网上服务大厅 · 服务目录'),
      actions: [
        ThudoIconButton(
          tooltip: '刷新服务目录',
          onPressed: value.isLoading
              ? null
              : () => ref.read(thosServicesProvider.notifier).refresh(),
          icon: const Icon(Icons.refresh),
        ),
      ],
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 1120),
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: _body(context, value),
          ),
        ),
      ),
    );
  }

  Widget _body(BuildContext context, AsyncValue<ThosServices> value) {
    if (value.isLoading) {
      return const Center(child: ThudoActivityIndicator());
    }
    if (value.hasError) {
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
              onPress: () =>
                  ref.read(thosServicesProvider.notifier).refresh(),
              prefix: const Icon(Icons.refresh, size: 16),
              child: const Text('重试'),
            ),
          ],
        ),
      );
    }
    final result = value.requireValue;
    final query = _query.trim().toLowerCase();
    final openCount = result.items
        .where((item) => item.inOpenPeriod == true)
        .length;
    final items = result.items
        .where((item) {
          if (_onlyOpen && item.inOpenPeriod != true) return false;
          if (query.isEmpty) return true;
          return item.name.toLowerCase().contains(query) ||
              item.department.toLowerCase().contains(query);
        })
        .toList(growable: false);
    final time = DateFormat(
      'M月d日 HH:mm',
    ).format(campusWallTime(DateTime.parse(result.generatedAt)));
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        ThudoTextField(
          controller: _search,
          onChanged: (text) => setState(() => _query = text),
          prefixIcon: const Icon(Icons.search),
          label: const Text('搜索服务名称或部门'),
        ),
        const SizedBox(height: 10),
        Row(
          children: [
            Expanded(
              child: Text(
                '${result.complete ? result.items.length : '已读取 ${result.items.length}'} 项服务 · '
                '${result.source == 'cache' ? '上次读取' : '更新于'} $time',
                style: Theme.of(context).textTheme.bodySmall,
              ),
            ),
            const SizedBox(width: 8),
            ThudoFilterPill(
              key: const ValueKey('thos-services-only-open-toggle'),
              label: '仅看当前开放办理 ($openCount)',
              selected: _onlyOpen,
              onPressed: () => setState(() => _onlyOpen = !_onlyOpen),
            ),
          ],
        ),
        if (result.error != null) ...[
          const SizedBox(height: 8),
          Text(
            result.error!,
            style: TextStyle(color: Theme.of(context).colorScheme.error),
          ),
        ],
        const SizedBox(height: 14),
        Expanded(
          child: RefreshIndicator(
            onRefresh: () =>
                ref.read(thosServicesProvider.notifier).refresh(),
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
                : ListView.separated(
                    physics: const AlwaysScrollableScrollPhysics(),
                    itemCount: items.length,
                    separatorBuilder: (_, _) => const SizedBox(height: 8),
                    itemBuilder: (context, index) =>
                        _ServiceRow(item: items[index]),
                  ),
          ),
        ),
      ],
    );
  }
}

class _ServiceRow extends StatelessWidget {
  const _ServiceRow({required this.item});

  final ThosService item;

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

    return ThudoSurface(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
      child: Row(
        children: [
          Container(
            width: 40,
            height: 40,
            decoration: BoxDecoration(
              color: statusColor.withValues(alpha: 0.13),
              borderRadius: BorderRadius.circular(11),
              border: Border.all(color: statusColor.withValues(alpha: 0.25)),
            ),
            child: Icon(
              Icons.description_outlined,
              size: 20,
              color: statusColor,
            ),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  item.name,
                  style: theme.textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
                if (item.department.isNotEmpty) ...[
                  const SizedBox(height: 3),
                  Text(
                    item.department,
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: scheme.onSurfaceVariant,
                    ),
                  ),
                ],
              ],
            ),
          ),
          if (item.inOpenPeriod == false)
            Tooltip(
              message: '当前不在办理时段',
              child: Icon(Icons.schedule, color: tokens.warning, size: 18),
            ),
          if (item.inOpenPeriod == true)
            Tooltip(
              message: '当前可办理',
              child: Icon(
                Icons.check_circle_outline,
                color: tokens.success,
                size: 18,
              ),
            ),
          const SizedBox(width: 8),
          _foruiButton(
            context,
            variant: FButtonVariant.secondary,
            size: FButtonSizeVariant.sm,
            onPress: () => openAuthenticatedWebView(
              context,
              title: item.name,
              url: CampusWebViewRegistry.thosServiceUrl(item.id),
              subtitle: item.department.isNotEmpty ? item.department : '在线服务系统',
            ),
            prefix: const Icon(Icons.open_in_new_rounded, size: 16),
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
