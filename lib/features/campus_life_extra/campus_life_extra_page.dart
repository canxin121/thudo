import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:thukit/library_room.dart' as library_room;
import 'package:thukit/reserves.dart' as reserves;
import 'package:thukit/water.dart' as water;

import '../../core/widgets/thudo_surface.dart';
import '../../state/thukit_campus_life_extra_controller.dart';
import '../overview/overview_theme.dart';

class ReservesPage extends ConsumerStatefulWidget {
  const ReservesPage({super.key});

  @override
  ConsumerState<ReservesPage> createState() => _ReservesPageState();
}

class _ReservesPageState extends ConsumerState<ReservesPage> {
  final TextEditingController _queryController = TextEditingController();

  @override
  void dispose() {
    _queryController.dispose();
    super.dispose();
  }

  void _refresh() {
    final controller = ref.read(reservesSearchProvider.notifier);
    final query = _queryController.text.trim();
    if (query.isNotEmpty) {
      final page = query == controller.lastQuery ? controller.lastPage : 1;
      controller.search(query, page: page);
    } else if (controller.lastQuery.isNotEmpty) {
      controller.retry();
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = ThudoColors.of(context);
    final searchState = ref.watch(reservesSearchProvider);
    final controller = ref.read(reservesSearchProvider.notifier);
    final canRefresh =
        !searchState.isLoading && controller.lastQuery.isNotEmpty;

    return Scaffold(
      backgroundColor: colors.background,
      appBar: AppBar(
        title: const Text('教参检索'),
        actions: [
          IconButton(
            tooltip: '刷新',
            onPressed: canRefresh ? _refresh : null,
            icon: const Icon(Icons.refresh_rounded),
          ),
        ],
      ),
      body: _ReservesTab(
        queryController: _queryController,
        onOpenDetail: (book) => _openReserveDetailSheet(context, book),
      ),
    );
  }
}

class LibraryRoomsPage extends ConsumerWidget {
  const LibraryRoomsPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final colors = ThudoColors.of(context);
    return Scaffold(
      backgroundColor: colors.background,
      appBar: AppBar(
        title: const Text('图书馆研讨间'),
        actions: [
          IconButton(
            tooltip: '刷新',
            onPressed: () {
              ref.invalidate(libraryRoomCatalogProvider);
              ref.invalidate(libraryRoomRecordsProvider);
            },
            icon: const Icon(Icons.refresh_rounded),
          ),
        ],
      ),
      body: const _LibraryRoomTab(),
    );
  }
}

class DormWaterPage extends ConsumerStatefulWidget {
  const DormWaterPage({super.key});

  @override
  ConsumerState<DormWaterPage> createState() => _DormWaterPageState();
}

class _DormWaterPageState extends ConsumerState<DormWaterPage> {
  final TextEditingController _deliveryController = TextEditingController();

  @override
  void dispose() {
    _deliveryController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final colors = ThudoColors.of(context);
    return Scaffold(
      backgroundColor: colors.background,
      appBar: AppBar(title: const Text('宿舍订水')),
      body: _WaterTab(deliveryController: _deliveryController),
    );
  }
}

class CampusLifeExtraPage extends ConsumerStatefulWidget {
  const CampusLifeExtraPage({super.key, this.initialTabIndex = 0});

  final int initialTabIndex;

  @override
  ConsumerState<CampusLifeExtraPage> createState() =>
      _CampusLifeExtraPageState();
}

class _CampusLifeExtraPageState extends ConsumerState<CampusLifeExtraPage>
    with SingleTickerProviderStateMixin {
  late final TabController _tabController;
  final TextEditingController _reservesQueryController =
      TextEditingController();
  final TextEditingController _waterDeliveryController =
      TextEditingController();

  @override
  void initState() {
    super.initState();
    _tabController = TabController(
      length: 3,
      initialIndex: widget.initialTabIndex.clamp(0, 2).toInt(),
      vsync: this,
    );
  }

  @override
  void dispose() {
    _tabController.dispose();
    _reservesQueryController.dispose();
    _waterDeliveryController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final colors = ThudoColors.of(context);
    return Scaffold(
      backgroundColor: colors.background,
      appBar: AppBar(
        title: const Text('教参与生活拓展'),
        bottom: TabBar(
          controller: _tabController,
          isScrollable: true,
          tabAlignment: TabAlignment.start,
          dividerColor: Colors.transparent,
          labelPadding: const EdgeInsets.symmetric(horizontal: 16),
          tabs: const [
            Tab(text: '教参检索'),
            Tab(text: '研讨间'),
            Tab(text: '宿舍订水'),
          ],
        ),
      ),
      body: TabBarView(
        controller: _tabController,
        children: [
          _ReservesTab(
            queryController: _reservesQueryController,
            onOpenDetail: (book) => _openReserveDetailSheet(context, book),
          ),
          const _LibraryRoomTab(),
          _WaterTab(deliveryController: _waterDeliveryController),
        ],
      ),
    );
  }
}

Future<void> _openReserveDetailSheet(
  BuildContext context,
  reserves.ReservesBook book,
) async {
  final referenceId = book.referenceId;
  if (referenceId == null || referenceId.isEmpty) return;
  await showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (context) => _ReserveBookDetailSheet(
      bookTitle: book.title,
      referenceId: referenceId,
    ),
  );
}

class _ReservesTab extends ConsumerWidget {
  const _ReservesTab({
    required this.queryController,
    required this.onOpenDetail,
  });

  final TextEditingController queryController;
  final ValueChanged<reserves.ReservesBook> onOpenDetail;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final searchState = ref.watch(reservesSearchProvider);
    final controller = ref.read(reservesSearchProvider.notifier);
    final colors = ThudoColors.of(context);

    void submit([int page = 1]) {
      controller.search(queryController.text, page: page);
    }

    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 840),
        child: ListView(
          padding: const EdgeInsets.fromLTRB(20, 18, 20, 32),
          children: [
            ThudoSurface(
              padding: const EdgeInsets.all(16),
              child: Row(
                children: [
                  Expanded(
                    child: TextField(
                      key: const Key('reserves_search_field'),
                      controller: queryController,
                      textInputAction: TextInputAction.search,
                      onSubmitted: (_) => submit(),
                      decoration: const InputDecoration(
                        hintText: '输入教参书名关键字，如 微积分',
                        prefixIcon: Icon(Icons.menu_book_outlined),
                        border: OutlineInputBorder(),
                        isDense: true,
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  FilledButton.icon(
                    key: const Key('reserves_search_button'),
                    onPressed: () => submit(),
                    icon: const Icon(Icons.search_rounded),
                    label: const Text('检索'),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 14),
            searchState.when(
              loading: () => const _StatusCard(
                icon: Icons.hourglass_top_rounded,
                title: '正在检索馆藏教参…',
                loading: true,
              ),
              error: (error, _) => _ErrorCard(
                message: campusLifeExtraErrorMessage(error),
                onRetry: controller.retry,
              ),
              data: (result) {
                if (result == null) {
                  return const _StatusCard(
                    icon: Icons.auto_stories_outlined,
                    title: '馆藏教参检索',
                    subtitle: '输入书名关键字即可检索教参书目并查看章节目录。',
                  );
                }
                if (result.books.isEmpty) {
                  return const _StatusCard(
                    icon: Icons.search_off_rounded,
                    title: '未找到匹配的教参书籍',
                    subtitle: '可以尝试缩短或更换书名关键字后重新检索。',
                  );
                }
                final hasPrev = result.page > 1;
                final hasNext = BigInt.from(result.page) < result.pageCount;
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Padding(
                      padding: const EdgeInsets.only(bottom: 10, left: 4),
                      child: Text(
                        '共 ${result.total} 条结果 · 第 ${result.page}/${result.pageCount} 页',
                        style: Theme.of(
                          context,
                        ).textTheme.bodySmall?.copyWith(color: colors.muted),
                      ),
                    ),
                    for (final book in result.books) ...[
                      _ReserveBookCard(
                        book: book,
                        onTap: book.referenceId == null
                            ? null
                            : () => onOpenDetail(book),
                      ),
                      const SizedBox(height: 10),
                    ],
                    if (hasPrev || hasNext)
                      Row(
                        mainAxisAlignment: MainAxisAlignment.end,
                        children: [
                          OutlinedButton(
                            onPressed: hasPrev
                                ? () => submit(result.page - 1)
                                : null,
                            child: const Text('上一页'),
                          ),
                          const SizedBox(width: 8),
                          OutlinedButton(
                            onPressed: hasNext
                                ? () => submit(result.page + 1)
                                : null,
                            child: const Text('下一页'),
                          ),
                        ],
                      ),
                  ],
                );
              },
            ),
          ],
        ),
      ),
    );
  }
}

class _ReserveBookCard extends StatelessWidget {
  const _ReserveBookCard({required this.book, required this.onTap});

  final reserves.ReservesBook book;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final colors = ThudoColors.of(context);
    final textTheme = Theme.of(context).textTheme;
    return ThudoSurface(
      onTap: onTap,
      padding: const EdgeInsets.all(16),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          DecoratedBox(
            decoration: BoxDecoration(
              color: colors.primarySoft,
              borderRadius: BorderRadius.circular(12),
            ),
            child: SizedBox.square(
              dimension: 44,
              child: Icon(Icons.book_outlined, color: colors.primary),
            ),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(book.title, style: textTheme.titleMedium),
                if (book.author.isNotEmpty) ...[
                  const SizedBox(height: 4),
                  Text(
                    '作者：${book.author}',
                    style: textTheme.bodySmall?.copyWith(color: colors.muted),
                  ),
                ],
                if (book.publisher.isNotEmpty) ...[
                  const SizedBox(height: 2),
                  Text(
                    '出版社：${book.publisher}',
                    style: textTheme.bodySmall?.copyWith(color: colors.muted),
                  ),
                ],
                if (book.isbn.isNotEmpty) ...[
                  const SizedBox(height: 2),
                  Text(
                    'ISBN：${book.isbn}',
                    style: textTheme.bodySmall?.copyWith(color: colors.muted),
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(width: 8),
          if (onTap != null)
            Chip(
              label: const Text('查看章节'),
              backgroundColor: colors.primarySoft,
              side: BorderSide.none,
            )
          else
            Text(
              '暂无目录',
              style: textTheme.bodySmall?.copyWith(color: colors.muted),
            ),
        ],
      ),
    );
  }
}

class _ReserveBookDetailSheet extends ConsumerWidget {
  const _ReserveBookDetailSheet({
    required this.bookTitle,
    required this.referenceId,
  });

  final String bookTitle;
  final String referenceId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final detailAsync = ref.watch(reserveBookDetailProvider(referenceId));
    final colors = ThudoColors.of(context);
    final textTheme = Theme.of(context).textTheme;

    return DraggableScrollableSheet(
      expand: false,
      initialChildSize: 0.72,
      minChildSize: 0.45,
      maxChildSize: 0.92,
      builder: (context, scrollController) => Padding(
        padding: const EdgeInsets.fromLTRB(20, 4, 20, 24),
        child: detailAsync.when(
          loading: () => Center(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const CircularProgressIndicator(),
                const SizedBox(height: 12),
                Text('正在读取《$bookTitle》章节目录…'),
              ],
            ),
          ),
          error: (error, _) => Center(
            child: _ErrorCard(
              message: campusLifeExtraErrorMessage(error),
              onRetry: () =>
                  ref.invalidate(reserveBookDetailProvider(referenceId)),
            ),
          ),
          data: (detail) => ListView(
            controller: scrollController,
            children: [
              Text(
                detail.title.isNotEmpty ? detail.title : bookTitle,
                style: textTheme.titleLarge,
              ),
              const SizedBox(height: 8),
              Wrap(
                spacing: 12,
                runSpacing: 4,
                children: [
                  if (detail.author.isNotEmpty)
                    Text(
                      '作者：${detail.author}',
                      style: textTheme.bodySmall?.copyWith(color: colors.muted),
                    ),
                  if (detail.publisher.isNotEmpty)
                    Text(
                      '出版社：${detail.publisher}',
                      style: textTheme.bodySmall?.copyWith(color: colors.muted),
                    ),
                  if (detail.version.isNotEmpty)
                    Text(
                      '版次：${detail.version}',
                      style: textTheme.bodySmall?.copyWith(color: colors.muted),
                    ),
                  if (detail.volume.isNotEmpty)
                    Text(
                      '卷册：${detail.volume}',
                      style: textTheme.bodySmall?.copyWith(color: colors.muted),
                    ),
                  if (detail.isbn.isNotEmpty)
                    Text(
                      'ISBN：${detail.isbn}',
                      style: textTheme.bodySmall?.copyWith(color: colors.muted),
                    ),
                ],
              ),
              const SizedBox(height: 16),
              Text(
                '章节目录（${detail.chapters.length}）',
                style: textTheme.titleMedium,
              ),
              const SizedBox(height: 10),
              if (detail.chapters.isEmpty)
                const _StatusCard(
                  icon: Icons.list_alt_outlined,
                  title: '暂无章节目录',
                  subtitle: '该教参暂未提供可展示的章节列表。',
                )
              else
                for (var i = 0; i < detail.chapters.length; i++) ...[
                  ThudoSurface(
                    tone: ThudoSurfaceTone.subtle,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 12,
                    ),
                    child: Row(
                      children: [
                        Text(
                          '${i + 1}.',
                          style: textTheme.labelMedium?.copyWith(
                            color: colors.primary,
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Text(
                            detail.chapters[i].title,
                            style: textTheme.bodyMedium,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 8),
                ],
            ],
          ),
        ),
      ),
    );
  }
}

class _LibraryRoomTab extends ConsumerWidget {
  const _LibraryRoomTab();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final recordsAsync = ref.watch(libraryRoomRecordsProvider);
    final catalogAsync = ref.watch(libraryRoomCatalogProvider);
    final colors = ThudoColors.of(context);
    final textTheme = Theme.of(context).textTheme;

    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 840),
        child: RefreshIndicator(
          onRefresh: () async {
            ref.invalidate(libraryRoomRecordsProvider);
            ref.invalidate(libraryRoomCatalogProvider);
            try {
              await Future.wait<Object?>([
                ref.read(libraryRoomRecordsProvider.future),
                ref.read(libraryRoomCatalogProvider.future),
              ]);
            } on Object {
              // Error states are rendered by the provider watchers.
            }
          },
          child: ListView(
            physics: const AlwaysScrollableScrollPhysics(),
            padding: const EdgeInsets.fromLTRB(20, 18, 20, 32),
            children: [
              Text('我的预约记录', style: textTheme.titleMedium),
              const SizedBox(height: 10),
              recordsAsync.when(
                loading: () => const _StatusCard(
                  icon: Icons.event_note_outlined,
                  title: '正在读取研讨间预约记录…',
                  loading: true,
                ),
                error: (error, _) => _ErrorCard(
                  message: campusLifeExtraErrorMessage(error),
                  onRetry: () => ref.invalidate(libraryRoomRecordsProvider),
                ),
                data: (records) {
                  if (records.isEmpty) {
                    return const _StatusCard(
                      icon: Icons.event_available_outlined,
                      title: '近期暂无研讨间预约记录',
                      subtitle: '下拉可刷新最新预约状态。',
                    );
                  }
                  return Column(
                    children: [
                      for (final record in records) ...[
                        _LibraryRoomRecordCard(record: record),
                        const SizedBox(height: 10),
                      ],
                    ],
                  );
                },
              ),
              const SizedBox(height: 18),
              Row(
                children: [
                  Text('可预约研讨间目录', style: textTheme.titleMedium),
                  const Spacer(),
                  if (catalogAsync.value != null)
                    Text(
                      '共 ${catalogAsync.value!.roomCount} 间',
                      style: textTheme.bodySmall?.copyWith(color: colors.muted),
                    ),
                ],
              ),
              const SizedBox(height: 10),
              catalogAsync.when(
                loading: () => const _StatusCard(
                  icon: Icons.meeting_room_outlined,
                  title: '正在读取研讨间目录…',
                  loading: true,
                ),
                error: (error, _) => _ErrorCard(
                  message: campusLifeExtraErrorMessage(error),
                  onRetry: () => ref.invalidate(libraryRoomCatalogProvider),
                ),
                data: (catalog) {
                  if (catalog.isEmpty || catalog.kinds.isEmpty) {
                    return const _StatusCard(
                      icon: Icons.meeting_room_outlined,
                      title: '当前暂无可预约研讨间',
                      subtitle: '下拉可刷新开放情况。',
                    );
                  }
                  return Column(
                    children: [
                      for (final kind in catalog.kinds) ...[
                        _LibraryRoomKindCard(kind: kind),
                        const SizedBox(height: 12),
                      ],
                    ],
                  );
                },
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _LibraryRoomRecordCard extends StatelessWidget {
  const _LibraryRoomRecordCard({required this.record});

  final library_room.LibraryRoomRecord record;

  @override
  Widget build(BuildContext context) {
    final colors = ThudoColors.of(context);
    final textTheme = Theme.of(context).textTheme;
    final memberNames = record.members
        .map((m) => m.name)
        .where((n) => n.isNotEmpty)
        .join('、');

    return ThudoSurface(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.meeting_room_rounded, color: colors.primary, size: 20),
              const SizedBox(width: 8),
              Expanded(
                child: Text(record.deviceName, style: textTheme.titleMedium),
              ),
              Text(
                record.kindName,
                style: textTheme.bodySmall?.copyWith(color: colors.muted),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            '${record.date}  ${record.beginTime} - ${record.endTime}',
            style: textTheme.bodyMedium?.copyWith(color: colors.ink),
          ),
          if (record.name.isNotEmpty) ...[
            const SizedBox(height: 4),
            Text(
              '预约主题：${record.name}',
              style: textTheme.bodySmall?.copyWith(color: colors.muted),
            ),
          ],
          if (memberNames.isNotEmpty) ...[
            const SizedBox(height: 4),
            Text(
              '参与成员：$memberNames',
              style: textTheme.bodySmall?.copyWith(color: colors.muted),
            ),
          ],
        ],
      ),
    );
  }
}

class _LibraryRoomKindCard extends StatelessWidget {
  const _LibraryRoomKindCard({required this.kind});

  final library_room.LibraryRoomKind kind;

  @override
  Widget build(BuildContext context) {
    final colors = ThudoColors.of(context);
    final textTheme = Theme.of(context).textTheme;
    return ThudoSurface(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(kind.kindName, style: textTheme.titleMedium),
              ),
              Text(
                '${kind.rooms.length} 间',
                style: textTheme.bodySmall?.copyWith(color: colors.muted),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final room in kind.rooms)
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 8,
                  ),
                  decoration: BoxDecoration(
                    color: colors.surfaceSubtle,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: colors.border),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(room.name, style: textTheme.bodyMedium),
                      Text(
                        '最短预约 ${room.minReserveMinutes} 分钟',
                        style: textTheme.labelSmall?.copyWith(
                          color: colors.muted,
                        ),
                      ),
                    ],
                  ),
                ),
            ],
          ),
        ],
      ),
    );
  }
}

class _WaterTab extends ConsumerWidget {
  const _WaterTab({required this.deliveryController});

  final TextEditingController deliveryController;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final userAsync = ref.watch(waterUserLookupProvider);
    final brandsAsync = ref.watch(waterBrandsProvider);
    final controller = ref.read(waterUserLookupProvider.notifier);
    final colors = ThudoColors.of(context);
    final textTheme = Theme.of(context).textTheme;

    void submit() {
      controller.lookup(deliveryController.text);
    }

    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 840),
        child: ListView(
          padding: const EdgeInsets.fromLTRB(20, 18, 20, 32),
          children: [
            Text('配送号查询', style: textTheme.titleMedium),
            const SizedBox(height: 10),
            ThudoSurface(
              padding: const EdgeInsets.all(16),
              child: Row(
                children: [
                  Expanded(
                    child: TextField(
                      key: const Key('water_delivery_field'),
                      controller: deliveryController,
                      textInputAction: TextInputAction.search,
                      onSubmitted: (_) => submit(),
                      decoration: const InputDecoration(
                        hintText: '输入清紫源泉配送号',
                        prefixIcon: Icon(Icons.water_drop_outlined),
                        border: OutlineInputBorder(),
                        isDense: true,
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  FilledButton.icon(
                    key: const Key('water_lookup_button'),
                    onPressed: submit,
                    icon: const Icon(Icons.search_rounded),
                    label: const Text('查询'),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 12),
            userAsync.when(
              loading: () => const _StatusCard(
                icon: Icons.water_drop_outlined,
                title: '正在查询配送信息…',
                loading: true,
              ),
              error: (error, _) => _ErrorCard(
                message: campusLifeExtraErrorMessage(error),
                onRetry: controller.retry,
              ),
              data: (user) {
                if (user == null) {
                  return const _StatusCard(
                    icon: Icons.local_drink_outlined,
                    title: '宿舍桶装水信息查询',
                    subtitle: '输入宿舍水站配送号即可查询登记户名与配送地址（仅支持只读查询）。',
                  );
                }
                return ThudoSurface(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Icon(
                            Icons.verified_user_outlined,
                            color: colors.primary,
                            size: 20,
                          ),
                          const SizedBox(width: 8),
                          Text('配送登记信息', style: textTheme.titleMedium),
                        ],
                      ),
                      const SizedBox(height: 10),
                      Text('户名：${user.name}', style: textTheme.bodyMedium),
                      const SizedBox(height: 4),
                      Text('配送地址：${user.address}', style: textTheme.bodyMedium),
                    ],
                  ),
                );
              },
            ),
            const SizedBox(height: 20),
            Text('可选水品', style: textTheme.titleMedium),
            const SizedBox(height: 10),
            brandsAsync.when(
              loading: () => const _StatusCard(
                icon: Icons.water_outlined,
                title: '正在读取水品列表…',
                loading: true,
              ),
              error: (error, _) => _ErrorCard(
                message: campusLifeExtraErrorMessage(error),
                onRetry: () => ref.invalidate(waterBrandsProvider),
              ),
              data: (brands) {
                if (brands.isEmpty) {
                  return const _StatusCard(
                    icon: Icons.water_outlined,
                    title: '暂无可用水品信息',
                  );
                }
                return ThudoSurface(
                  padding: const EdgeInsets.all(16),
                  child: Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      for (final brand in brands) _WaterBrandChip(brand: brand),
                    ],
                  ),
                );
              },
            ),
          ],
        ),
      ),
    );
  }
}

class _WaterBrandChip extends StatelessWidget {
  const _WaterBrandChip({required this.brand});

  final water.WaterBrandOption brand;

  @override
  Widget build(BuildContext context) {
    final colors = ThudoColors.of(context);
    return Chip(
      avatar: Icon(Icons.water_drop_outlined, size: 18, color: colors.primary),
      label: Text(brand.label),
      backgroundColor: colors.primarySoft,
      side: BorderSide.none,
    );
  }
}

class _StatusCard extends StatelessWidget {
  const _StatusCard({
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
      padding: const EdgeInsets.all(22),
      child: Column(
        children: [
          if (loading)
            const SizedBox.square(
              dimension: 28,
              child: CircularProgressIndicator(strokeWidth: 2.5),
            )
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

class _ErrorCard extends StatelessWidget {
  const _ErrorCard({required this.message, required this.onRetry});

  final String message;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) => ThudoSurface(
    padding: const EdgeInsets.all(22),
    child: Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        const Icon(Icons.cloud_off_outlined, size: 30),
        const SizedBox(height: 8),
        Text(message, textAlign: TextAlign.center),
        const SizedBox(height: 12),
        FilledButton.icon(
          onPressed: onRetry,
          icon: const Icon(Icons.refresh_rounded),
          label: const Text('重试'),
        ),
      ],
    ),
  );
}
