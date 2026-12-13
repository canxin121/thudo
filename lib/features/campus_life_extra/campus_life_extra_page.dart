import 'package:forui/forui.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:thukit/library_room.dart' as library_room;
import 'package:thukit/reserves.dart' as reserves;
import 'package:thukit/water.dart' as water;

import '../../core/core.dart' hide ThudoColors;
import '../../data/campus_runtime.dart';
import '../../state/campus_auth_controller.dart';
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
    final searchState = ref.watch(reservesSearchProvider);
    final controller = ref.read(reservesSearchProvider.notifier);
    final canRefresh =
        !searchState.isLoading && controller.lastQuery.isNotEmpty;

    return ThudoPageScaffold(
      title: const Text('教参检索'),
      actions: [
        ThudoIconButton(
          tooltip: '刷新',
          onPressed: canRefresh ? _refresh : null,
          icon: const Icon(Icons.refresh_rounded),
        ),
      ],
      child: _ReservesTab(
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
    return ThudoPageScaffold(
      title: const Text('图书馆研讨间'),
      actions: [
        ThudoIconButton(
          tooltip: '刷新',
          onPressed: () {
            ref.invalidate(libraryRoomCatalogProvider);
            ref.invalidate(libraryRoomRecordsProvider);
          },
          icon: const Icon(Icons.refresh_rounded),
        ),
      ],
      child: const _LibraryRoomTab(),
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
    return ThudoPageScaffold(
      title: const Text('宿舍订水'),
      child: _WaterTab(deliveryController: _deliveryController),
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

class _CampusLifeExtraPageState extends ConsumerState<CampusLifeExtraPage> {
  final TextEditingController _reservesQueryController =
      TextEditingController();
  final TextEditingController _waterDeliveryController =
      TextEditingController();

  @override
  void dispose() {
    _reservesQueryController.dispose();
    _waterDeliveryController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return ThudoPageScaffold(
      title: const Text('教参与生活拓展'),
      child: Column(
        children: [
          Expanded(
            child: ThudoTabs(
              initialIndex: widget.initialTabIndex.clamp(0, 2).toInt(),
              scrollable: true,
              expands: true,
              tabs: [
                ThudoTabItem(
                  label: '教参检索',
                  child: _ReservesTab(
                    queryController: _reservesQueryController,
                    onOpenDetail: (book) =>
                        _openReserveDetailSheet(context, book),
                  ),
                ),
                const ThudoTabItem(
                  label: '研讨间',
                  child: _LibraryRoomTab(),
                ),
                ThudoTabItem(
                  label: '宿舍订水',
                  child: _WaterTab(deliveryController: _waterDeliveryController),
                ),
              ],
            ),
          ),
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
  await showThudoDialog<void>(
    context: context,
    builder: (context) => ThudoDialog(
      constraints: const BoxConstraints(maxWidth: 620, maxHeight: 660),
      body: SizedBox(
        width: 560,
        height: 540,
        child: _ReserveBookDetailSheet(
          bookTitle: book.title,
          referenceId: referenceId,
        ),
      ),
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
        constraints: const BoxConstraints(maxWidth: 1120),
        child: ListView(
          padding: const EdgeInsets.fromLTRB(20, 18, 20, 32),
          children: [
            ThudoSurface(
              padding: const EdgeInsets.all(16),
              child: Row(
                children: [
                  Expanded(
                    child: ThudoTextField(
                      key: const Key('reserves_search_field'),
                      controller: queryController,
                      textInputAction: TextInputAction.search,
                      onSubmitted: (_) => submit(),
                      hint: '输入教参书名关键字，如 微积分',
                      prefixIcon: const Icon(Icons.menu_book_outlined),
                    ),
                  ),
                  const SizedBox(width: 10),
                  _foruiButton(
                    context,
                    key: const Key('reserves_search_button'),
                    variant: FButtonVariant.primary,
                    size: FButtonSizeVariant.sm,
                                        onPress: () => submit(),
                    prefix: const Icon(Icons.search_rounded, size: 16),
                    child: const Text('检索'),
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
                          _foruiButton(
                            context,
                            variant: FButtonVariant.outline,
                            size: FButtonSizeVariant.sm,
                                                        onPress: hasPrev
                                ? () => submit(result.page - 1)
                                : null,
                            child: const Text('上一页'),
                          ),
                          const SizedBox(width: 8),
                          _foruiButton(
                            context,
                            variant: FButtonVariant.outline,
                            size: FButtonSizeVariant.sm,
                                                        onPress: hasNext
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
          // Skeuomorphic textbook cover with spine bevel
          Container(
            width: 44,
            height: 56,
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [
                  colors.primary,
                  colors.primary.withValues(alpha: 0.72),
                ],
              ),
              borderRadius: const BorderRadius.only(
                topLeft: Radius.circular(4),
                bottomLeft: Radius.circular(4),
                topRight: Radius.circular(9),
                bottomRight: Radius.circular(9),
              ),
              boxShadow: [
                BoxShadow(
                  color: colors.primary.withValues(alpha: 0.22),
                  blurRadius: 6,
                  offset: const Offset(0, 2),
                ),
              ],
            ),
            child: Row(
              children: [
                Container(
                  width: 6,
                  decoration: BoxDecoration(
                    color: Colors.black.withValues(alpha: 0.18),
                    borderRadius: const BorderRadius.only(
                      topLeft: Radius.circular(4),
                      bottomLeft: Radius.circular(4),
                    ),
                  ),
                ),
                const Expanded(
                  child: Center(
                    child: Icon(
                      Icons.menu_book_rounded,
                      size: 20,
                      color: Colors.white,
                    ),
                  ),
                ),
              ],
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
            thudoEnsureForuiTheme(
              context,
              FBadge(
                variant: FBadgeVariant.secondary,
                child: const Text('查看章节'),
              ),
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
                            children: [
                const ThudoActivityIndicator(),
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
        constraints: const BoxConstraints(maxWidth: 1120),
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

class _LibraryRoomRecordCard extends ConsumerWidget {
  const _LibraryRoomRecordCard({required this.record});

  final library_room.LibraryRoomRecord record;

  Future<void> _confirmCancel(BuildContext context, WidgetRef ref) async {
    final cancelled = await showThudoDialog<bool>(
      context: context,
      builder: (_) => _LibraryRoomCancelDialog(record: record),
    );
    if (cancelled == true) {
      ref.invalidate(libraryRoomRecordsProvider);
      if (context.mounted) {
        showThudoToast(context, '已取消 ${record.deviceName} 预约');
      }
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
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
          const SizedBox(height: 8),
          Row(
            mainAxisAlignment: MainAxisAlignment.end,
            children: [
              _foruiButton(
                context,
                key: ValueKey(
                  'library-room-cancel-${record.deviceName}-${record.date}-${record.beginTime}',
                ),
                variant: FButtonVariant.ghost,
                size: FButtonSizeVariant.sm,
                                onPress: () => _confirmCancel(context, ref),
                prefix: const Icon(Icons.cancel_outlined, size: 16),
                child: const Text('取消预约'),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _LibraryRoomKindCard extends ConsumerWidget {
  const _LibraryRoomKindCard({required this.kind});

  final library_room.LibraryRoomKind kind;

  Future<void> _openNativeReserve(
    BuildContext context,
    WidgetRef ref, {
    library_room.LibraryRoom? initialRoom,
  }) async {
    if (kind.rooms.isEmpty) return;
    final reserved = await showThudoDialog<bool>(
      context: context,
      builder: (_) => _LibraryRoomReserveDialog(
        kind: kind,
        initialRoom: initialRoom,
      ),
    );
    if (reserved == true) {
      ref.invalidate(libraryRoomRecordsProvider);
      if (context.mounted) {
        showThudoToast(
          context,
          '已提交 ${initialRoom?.name ?? kind.kindName} 研讨间预约，正在刷新记录',
        );
      }
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final colors = ThudoColors.of(context);
    final textTheme = Theme.of(context).textTheme;
    return ThudoSurface(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 8,
            runSpacing: 6,
            children: [
              Row(
                                children: [
                  Text(kind.kindName, style: textTheme.titleMedium),
                  const SizedBox(width: 8),
                  Text(
                    '${kind.rooms.length} 间',
                    style: textTheme.bodySmall?.copyWith(color: colors.muted),
                  ),
                ],
              ),
              Wrap(
                spacing: 6,
                runSpacing: 4,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  _foruiButton(
                    context,
                    key: ValueKey('library-room-native-reserve-${kind.kindId}'),
                    variant: FButtonVariant.secondary,
                    size: FButtonSizeVariant.sm,
                                        onPress: kind.rooms.isEmpty
                        ? null
                        : () => _openNativeReserve(context, ref),
                    prefix: const Icon(Icons.event_available_outlined, size: 16),
                    child: const Text('原生预约'),
                  ),
                  _foruiButton(
                    context,
                    key: ValueKey('library-room-web-reserve-${kind.kindId}'),
                    variant: FButtonVariant.ghost,
                    size: FButtonSizeVariant.sm,
                                        onPress: () => openAuthenticatedWebView(
                      context,
                      title: '研讨间预约 · ${kind.kindName}',
                      url: CampusWebViewRegistry.seminarRoomBookingUrl,
                      subtitle: '免登录安全预约页',
                      onClosed: () {
                        ref.invalidate(libraryRoomRecordsProvider);
                        ref.invalidate(libraryRoomCatalogProvider);
                      },
                    ),
                    prefix: const Icon(Icons.open_in_browser_outlined, size: 16),
                    child: const Text('在浏览器中预约'),
                  ),
                ],
              ),
            ],
          ),
          const SizedBox(height: 10),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final room in kind.rooms)
                ThudoTappable(
                  onTap: () =>
                      _openNativeReserve(context, ref, initialRoom: room),
                  child: Container(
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
        constraints: const BoxConstraints(maxWidth: 1120),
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
                    child: ThudoTextField(
                      key: const Key('water_delivery_field'),
                      controller: deliveryController,
                      textInputAction: TextInputAction.search,
                      onSubmitted: (_) => submit(),
                      hint: '输入清紫源泉配送号',
                      prefixIcon: const Icon(Icons.water_drop_outlined),
                    ),
                  ),
                  const SizedBox(width: 10),
                  _foruiButton(
                    context,
                    key: const Key('water_lookup_button'),
                    variant: FButtonVariant.primary,
                    size: FButtonSizeVariant.sm,
                                        onPress: submit,
                    prefix: const Icon(Icons.search_rounded, size: 16),
                    child: const Text('查询'),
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
            const SizedBox(height: 20),
            _WaterOrderingGuideCard(
              deliveryId: deliveryController.text.trim(),
              user: userAsync.value,
            ),
          ],
        ),
      ),
    );
  }
}

class _WaterOrderingGuideCard extends StatelessWidget {
  const _WaterOrderingGuideCard({
    required this.deliveryId,
    required this.user,
  });

  final String deliveryId;
  final water.WaterUser? user;

  Future<void> _copyInfo(BuildContext context) async {
    final lines = <String>[
      if (deliveryId.isNotEmpty) '配送号：$deliveryId',
      if (user != null) '户名：${user!.name}',
      if (user != null) '配送地址：${user!.address}',
    ];
    if (lines.isEmpty) return;
    await Clipboard.setData(ClipboardData(text: lines.join('\n')));
    if (context.mounted) {
      showThudoToast(context, '已复制配送登记信息，可直接粘贴下单');
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = ThudoColors.of(context);
    final textTheme = Theme.of(context).textTheme;
    final hasCopyableInfo = deliveryId.isNotEmpty || user != null;
    return ThudoSurface(
      key: const ValueKey('dorm-water-guide-card'),
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.info_outline_rounded, color: colors.primary, size: 20),
              const SizedBox(width: 8),
              Expanded(
                child: Text('订水指引', style: textTheme.titleMedium),
              ),
              if (hasCopyableInfo)
                _foruiButton(
                  context,
                  key: const ValueKey('dorm-water-copy-info'),
                  variant: FButtonVariant.ghost,
                  size: FButtonSizeVariant.sm,
                                    onPress: () => _copyInfo(context),
                  prefix: const Icon(Icons.copy_rounded, size: 16),
                  child: const Text('复制配送信息'),
                ),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            '1. 在上方输入宿舍水站配送号，核对登记户名与配送地址。\n'
            '2. 参考上方可选水品列表确认所需桶装水品牌。\n'
            '3. 当前水站下单需通过校内紫荆水站官方小程序或联系所属宿舍楼水站提交配送单（本页提供只读信息核对与一键复制）。',
            style: textTheme.bodySmall?.copyWith(
              color: colors.muted,
              height: 1.5,
            ),
          ),
        ],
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
    return thudoEnsureForuiTheme(
      context,
      FBadge(
        variant: FBadgeVariant.secondary,
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.water_drop_outlined, size: 15, color: colors.primary),
            const SizedBox(width: 4),
            Text(brand.label),
          ],
        ),
      ),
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

class _ErrorCard extends StatelessWidget {
  const _ErrorCard({required this.message, required this.onRetry});

  final String message;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) => ThudoSurface(
    padding: const EdgeInsets.all(22),
    child: Column(
            children: [
        const Icon(Icons.cloud_off_outlined, size: 30),
        const SizedBox(height: 8),
        Text(message, textAlign: TextAlign.center),
        const SizedBox(height: 12),
        _foruiButton(
          context,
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


class _LibraryRoomCancelDialog extends ConsumerStatefulWidget {
  const _LibraryRoomCancelDialog({required this.record});

  final library_room.LibraryRoomRecord record;

  @override
  ConsumerState<_LibraryRoomCancelDialog> createState() =>
      _LibraryRoomCancelDialogState();
}

class _LibraryRoomCancelDialogState
    extends ConsumerState<_LibraryRoomCancelDialog> {
  late final TextEditingController _uuidController;
  var _submitting = false;
  String? _errorText;

  @override
  void initState() {
    super.initState();
    _uuidController = TextEditingController();
  }

  @override
  void dispose() {
    _uuidController.dispose();
    super.dispose();
  }

  Future<void> _submitCancel() async {
    if (_submitting) return;
    setState(() {
      _submitting = true;
      _errorText = null;
    });
    try {
      final runtime = await ref.read(campusRuntimeProvider.future);
      if (runtime is! SafeCampusActionsRuntimeGateway) {
        throw StateError('当前运行时暂不支持原生取消研读间预约');
      }
      final safeGateway = runtime as SafeCampusActionsRuntimeGateway;
      final typedUuid = _uuidController.text.trim();
      final record = widget.record;
      final fallbackUuid = record.name.trim().isNotEmpty
          ? record.name.trim()
          : '${record.deviceName}_${record.date}_${record.beginTime}';
      final result = await safeGateway.cancelLibraryRoomReservation(
        uuid: typedUuid.isNotEmpty ? typedUuid : fallbackUuid,
      );
      if (result.error != null && result.error!.trim().isNotEmpty) {
        throw StateError(result.error!.trim());
      }
      if (!mounted) return;
      Navigator.of(context).pop(true);
    } on Object catch (error) {
      if (!mounted) return;
      setState(() {
        _submitting = false;
        _errorText = runtimeErrorMessage(error);
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final record = widget.record;
    return ThudoDialog(
      title: const Text('取消研读间预约'),
      body: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('确认取消 ${record.deviceName} 的预约？'),
          const SizedBox(height: 6),
          Text(
            '${record.date}  ${record.beginTime} - ${record.endTime}',
            style: Theme.of(context).textTheme.bodySmall,
          ),
          const SizedBox(height: 12),
          ThudoTextField(
            controller: _uuidController,
            enabled: !_submitting,
            label: const Text('预约编号 UUID（可选）'),
            hint: '留空将使用当前预约记录标识',
          ),
          if (_submitting) ...[
            const SizedBox(height: 12),
            const LinearProgressIndicator(minHeight: 2),
          ],
          if (_errorText != null) ...[
            const SizedBox(height: 10),
            Text(
              _errorText!,
              style: TextStyle(color: Theme.of(context).colorScheme.error),
            ),
          ],
        ],
      ),
      actions: [
        _foruiButton(
          context,
          variant: FButtonVariant.ghost,
          size: FButtonSizeVariant.sm,
                    onPress: _submitting ? null : () => Navigator.of(context).pop(false),
          child: const Text('返回'),
        ),
        _foruiButton(
          context,
          key: const ValueKey('library-room-cancel-confirm'),
          variant: FButtonVariant.destructive,
          size: FButtonSizeVariant.sm,
                    onPress: _submitting ? null : _submitCancel,
          child: const Text('确认取消'),
        ),
      ],
    );
  }
}


class _LibraryRoomReserveDialog extends ConsumerStatefulWidget {
  const _LibraryRoomReserveDialog({
    required this.kind,
    this.initialRoom,
  });

  final library_room.LibraryRoomKind kind;
  final library_room.LibraryRoom? initialRoom;

  @override
  ConsumerState<_LibraryRoomReserveDialog> createState() =>
      _LibraryRoomReserveDialogState();
}

class _LibraryRoomReserveDialogState
    extends ConsumerState<_LibraryRoomReserveDialog> {
  static const List<String> _timeSlots = <String>[
    '08:00',
    '08:30',
    '09:00',
    '09:30',
    '10:00',
    '10:30',
    '11:00',
    '11:30',
    '12:00',
    '12:30',
    '13:00',
    '13:30',
    '14:00',
    '14:30',
    '15:00',
    '15:30',
    '16:00',
    '16:30',
    '17:00',
    '17:30',
    '18:00',
    '18:30',
    '19:00',
    '19:30',
    '20:00',
    '20:30',
    '21:00',
    '21:30',
    '22:00',
  ];

  late library_room.LibraryRoom _selectedRoom;
  late DateTime _selectedDate;
  late String _beginTime;
  late String _endTime;
  late final TextEditingController _topicController;
  late final TextEditingController _applicantAccNoController;
  late final TextEditingController _memberAccNosController;
  late final TextEditingController _memoController;
  var _submitting = false;
  String? _errorText;

  @override
  void initState() {
    super.initState();
    _selectedRoom = widget.initialRoom ?? widget.kind.rooms.first;
    final now = DateTime.now();
    _selectedDate = DateTime(now.year, now.month, now.day);
    _beginTime = '14:00';
    _endTime = '16:00';
    _topicController = TextEditingController(text: '小组讨论');
    _applicantAccNoController = TextEditingController();
    _memberAccNosController = TextEditingController();
    _memoController = TextEditingController();
  }

  @override
  void dispose() {
    _topicController.dispose();
    _applicantAccNoController.dispose();
    _memberAccNosController.dispose();
    _memoController.dispose();
    super.dispose();
  }

  String _formatDate(DateTime date) {
    final month = date.month.toString().padLeft(2, '0');
    final day = date.day.toString().padLeft(2, '0');
    return '${date.year}-$month-$day';
  }

  int _slotMinutes(String hhmm) {
    final parts = hhmm.split(':');
    return int.parse(parts[0]) * 60 + int.parse(parts[1]);
  }

  Future<void> _pickDate() async {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final picked = await showDatePicker(
      context: context,
      initialDate: _selectedDate.isBefore(today) ? today : _selectedDate,
      firstDate: today,
      lastDate: today.add(const Duration(days: 14)),
    );
    if (picked != null && mounted) {
      setState(() => _selectedDate = picked);
    }
  }

  Future<void> _submit() async {
    if (_submitting) return;
    final topic = _topicController.text.trim();
    if (topic.isEmpty) {
      setState(() => _errorText = '请填写预约主题');
      return;
    }
    final applicantText = _applicantAccNoController.text.trim();
    final applicantAccNo = BigInt.tryParse(applicantText);
    if (applicantAccNo == null || applicantAccNo <= BigInt.zero) {
      setState(() => _errorText = '请填写有效的申请人账号编号（纯数字）');
      return;
    }
    final durationMinutes = _slotMinutes(_endTime) - _slotMinutes(_beginTime);
    if (durationMinutes <= 0) {
      setState(() => _errorText = '结束时间需晚于开始时间');
      return;
    }
    if (_selectedRoom.minReserveMinutes > BigInt.zero &&
        BigInt.from(durationMinutes) < _selectedRoom.minReserveMinutes) {
      setState(
        () => _errorText =
            '该研讨间最短预约时长为 ${_selectedRoom.minReserveMinutes} 分钟',
      );
      return;
    }

    final memberAccNos = <BigInt>[];
    final rawMembers = _memberAccNosController.text.trim();
    if (rawMembers.isNotEmpty) {
      for (final token in rawMembers.split(RegExp(r'[\s,，、;；]+'))) {
        if (token.isEmpty) continue;
        final parsed = BigInt.tryParse(token);
        if (parsed == null || parsed <= BigInt.zero) {
          setState(() => _errorText = '参与成员账号编号格式不正确：$token');
          return;
        }
        memberAccNos.add(parsed);
      }
    }

    setState(() {
      _submitting = true;
      _errorText = null;
    });

    try {
      final runtime = await ref.read(campusRuntimeProvider.future);
      if (runtime is! SafeCampusActionsRuntimeGateway) {
        throw StateError('当前运行时暂不支持原生预约研讨间');
      }
      final safeGateway = runtime as SafeCampusActionsRuntimeGateway;
      final dateStr = _formatDate(_selectedDate);
      final memo = _memoController.text.trim();
      final result = await safeGateway.reserveLibraryRoom(
        deviceId: _selectedRoom.deviceId,
        applicantAccNo: applicantAccNo,
        beginTime: '$dateStr $_beginTime',
        endTime: '$dateStr $_endTime',
        topic: topic,
        memo: memo.isEmpty ? null : memo,
        memberAccNos: memberAccNos,
      );
      if (result.error != null && result.error!.trim().isNotEmpty) {
        throw StateError(result.error!.trim());
      }
      if (!mounted) return;
      Navigator.of(context).pop(true);
    } on Object catch (error) {
      if (!mounted) return;
      setState(() {
        _submitting = false;
        _errorText = runtimeErrorMessage(error);
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final dateText = _formatDate(_selectedDate);
    return ThudoDialog(
      title: Text('原生预约 · ${widget.kind.kindName}'),
      body: SizedBox(
        width: 440,
        child: SingleChildScrollView(
          child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              ThudoSelect<library_room.LibraryRoom>(
                key: const ValueKey('library-room-reserve-room'),
                label: '研讨间',
                value: _selectedRoom,
                enabled: !_submitting,
                options: [
                  for (final room in widget.kind.rooms)
                    ThudoSelectOption(
                      value: room,
                      label: '${room.name}（最短 ${room.minReserveMinutes} 分钟）',
                    ),
                ],
                onChanged: _submitting
                    ? null
                    : (value) {
                        if (value != null) {
                          setState(() => _selectedRoom = value);
                        }
                      },
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: InputDecorator(
                      decoration: const InputDecoration(
                        labelText: '预约日期',
                        isDense: true,
                      ),
                      child: Text(dateText),
                    ),
                  ),
                  const SizedBox(width: 8),
                  _foruiButton(
                    context,
                    key: const ValueKey('library-room-reserve-date'),
                    variant: FButtonVariant.outline,
                    size: FButtonSizeVariant.sm,
                                        onPress: _submitting ? null : _pickDate,
                    prefix: const Icon(Icons.calendar_today_outlined, size: 16),
                    child: const Text('选择日期'),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: ThudoSelect<String>(
                      key: const ValueKey('library-room-reserve-begin'),
                      label: '开始时间',
                      value: _beginTime,
                      enabled: !_submitting,
                      options: [
                        for (final slot in _timeSlots)
                          ThudoSelectOption(value: slot, label: slot),
                      ],
                      onChanged: _submitting
                          ? null
                          : (value) {
                              if (value != null) {
                                setState(() => _beginTime = value);
                              }
                            },
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: ThudoSelect<String>(
                      key: const ValueKey('library-room-reserve-end'),
                      label: '结束时间',
                      value: _endTime,
                      enabled: !_submitting,
                      options: [
                        for (final slot in _timeSlots)
                          ThudoSelectOption(value: slot, label: slot),
                      ],
                      onChanged: _submitting
                          ? null
                          : (value) {
                              if (value != null) {
                                setState(() => _endTime = value);
                              }
                            },
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              ThudoTextField(
                key: const ValueKey('library-room-reserve-topic'),
                controller: _topicController,
                enabled: !_submitting,
                label: const Text('预约主题'),
                hint: '例如：小组讨论 / 课程研讨',
              ),
              const SizedBox(height: 12),
              ThudoTextField(
                key: const ValueKey('library-room-reserve-applicant'),
                controller: _applicantAccNoController,
                enabled: !_submitting,
                keyboardType: TextInputType.number,
                label: const Text('申请人账号编号 (accNo)'),
                hint: '输入图书馆账号编号',
              ),
              const SizedBox(height: 12),
              ThudoTextField(
                key: const ValueKey('library-room-reserve-members'),
                controller: _memberAccNosController,
                enabled: !_submitting,
                label: const Text('参与成员账号编号（可选）'),
                hint: '多个编号用逗号或空格分隔',
              ),
              const SizedBox(height: 12),
              ThudoTextField(
                key: const ValueKey('library-room-reserve-memo'),
                controller: _memoController,
                enabled: !_submitting,
                label: const Text('备注（可选）'),
              ),
              if (_submitting) ...[
                const SizedBox(height: 12),
                const LinearProgressIndicator(minHeight: 2),
              ],
              if (_errorText != null) ...[
                const SizedBox(height: 10),
                Text(
                  _errorText!,
                  style: TextStyle(color: Theme.of(context).colorScheme.error),
                ),
              ],
            ],
          ),
        ),
      ),
      actions: [
        _foruiButton(
          context,
          variant: FButtonVariant.ghost,
          size: FButtonSizeVariant.sm,
                    onPress: _submitting ? null : () => Navigator.of(context).pop(false),
          child: const Text('取消'),
        ),
        _foruiButton(
          context,
          key: const ValueKey('library-room-reserve-confirm'),
          variant: FButtonVariant.primary,
          size: FButtonSizeVariant.sm,
                    onPress: _submitting ? null : _submit,
          child: const Text('提交预约'),
        ),
      ],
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
