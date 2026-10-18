import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../state/campus_auth_controller.dart' show runtimeErrorMessage;
import '../../../state/overview_controller.dart';
import '../../../state/thos_controller.dart';
import '../../thos/thos_pending.dart';
import '../overview_data.dart';
import 'overview_cards.dart';
import 'overview_glance_strip.dart' show overviewProvenance;

/// Both sections consume the App's existing account-bound providers.
class CampusTodosSection extends StatelessWidget {
  const CampusTodosSection({super.key, this.onViewAll, this.onLogin});

  final VoidCallback? onViewAll;
  final VoidCallback? onLogin;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      HomeworkTodoCard(onViewAll: onViewAll),
      const SizedBox(height: 10),
      ThosTodoCard(onViewAll: onViewAll, onLogin: onLogin),
    ],
  );
}

class HomeworkTodoCard extends ConsumerWidget {
  const HomeworkTodoCard({super.key, this.preview = true, this.onViewAll});

  final bool preview;
  final VoidCallback? onViewAll;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final value = ref.watch(overviewProvider);
    final data = value.value;
    final items = data?.todos ?? const <TodoItem>[];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        TodoCard(
          title: '课程作业',
          emptyMessage: '暂无未完成作业',
          items: preview ? items.take(5).toList(growable: false) : items,
          completed: const [],
          source: data?.source ?? OverviewSource.unknown,
          isLoading: value.isLoading && data == null,
          errorMessage: value.hasError
              ? runtimeErrorMessage(value.error!)
              : data?.sectionErrors.todos,
          onRetry: () => ref.read(overviewProvider.notifier).refresh(),
          onViewAll: onViewAll,
        ),
        if (data != null)
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 4, 12, 0),
            child: Text(
              [
                if (preview && items.length > 5) '显示前 5 项，共 ${items.length} 项',
                overviewProvenance(data),
                if (data.isRefreshing) '正在更新',
                if (data.refreshError != null)
                  data.refreshError!
                else if (data.freshness == OverviewFreshness.stale)
                  '正在显示上次记录，内容可能已有变化',
              ].join(' · '),
              style: Theme.of(context).textTheme.bodySmall,
            ),
          ),
      ],
    );
  }
}

class CampusTodosPage extends ConsumerWidget {
  const CampusTodosPage({super.key, this.onLogin});

  final VoidCallback? onLogin;

  @override
  Widget build(BuildContext context, WidgetRef ref) => Scaffold(
    appBar: AppBar(
      title: const Text('待办事项'),
      actions: [
        IconButton(
          tooltip: '刷新待办事项',
          onPressed:
              ref.watch(overviewProvider).isLoading ||
                  ref.watch(overviewProvider).value?.isRefreshing == true ||
                  ref.watch(thosPendingProvider).isLoading
              ? null
              : () async {
                  await Future.wait([
                    ref.read(overviewProvider.notifier).refresh(),
                    ref.read(thosPendingProvider.notifier).refresh(),
                  ]);
                },
          icon: const Icon(Icons.refresh),
        ),
      ],
    ),
    body: ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 900),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const HomeworkTodoCard(preview: false),
                const SizedBox(height: 16),
                ThosTodoCard(
                  onLogin: onLogin,
                  onViewAll: () => Navigator.of(context).push<void>(
                    MaterialPageRoute<void>(
                      builder: (_) => const ThosPendingPage(),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ],
    ),
  );
}
