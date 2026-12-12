import 'package:flutter/material.dart';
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

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final value = ref.watch(thosServicesProvider);
    return Scaffold(
      appBar: AppBar(
        title: const Text('网上服务大厅 · 服务目录'),
        actions: [
          IconButton(
            tooltip: '刷新服务目录',
            onPressed: value.isLoading
                ? null
                : () => ref.read(thosServicesProvider.notifier).refresh(),
            icon: const Icon(Icons.refresh),
          ),
        ],
      ),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 900),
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
      return const Center(child: CircularProgressIndicator());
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
            OutlinedButton.icon(
              onPressed: () =>
                  ref.read(thosServicesProvider.notifier).refresh(),
              icon: const Icon(Icons.refresh),
              label: const Text('重试'),
            ),
          ],
        ),
      );
    }
    final result = value.requireValue;
    final query = _query.trim().toLowerCase();
    final items = result.items
        .where((item) {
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
        TextField(
          controller: _search,
          onChanged: (text) => setState(() => _query = text),
          decoration: const InputDecoration(
            prefixIcon: Icon(Icons.search),
            labelText: '搜索服务名称或部门',
            border: OutlineInputBorder(),
          ),
        ),
        const SizedBox(height: 12),
        Text(
          '${result.complete ? result.items.length : '已读取 ${result.items.length}'} 项服务 · '
          '${result.source == 'cache' ? '上次读取' : '更新于'} $time',
          style: Theme.of(context).textTheme.bodySmall,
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
  Widget build(BuildContext context) => ThudoSurface(
    padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 14),
    child: Row(
      children: [
        const Icon(Icons.description_outlined),
        const SizedBox(width: 14),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(item.name, style: Theme.of(context).textTheme.titleMedium),
              if (item.department.isNotEmpty)
                Text(
                  item.department,
                  style: Theme.of(context).textTheme.bodySmall,
                ),
            ],
          ),
        ),
        if (item.inOpenPeriod == false)
          const Tooltip(message: '当前不在办理时段', child: Icon(Icons.schedule)),
        if (item.inOpenPeriod == true)
          const Tooltip(
            message: '当前可办理',
            child: Icon(Icons.check_circle_outline),
          ),
      ],
    ),
  );
}
