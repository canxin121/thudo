import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:forui/forui.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:thukit/info_portal.dart';
import 'package:thukit/library_room.dart' as library_room;
import 'package:thukit/reserves.dart' as reserves;
import 'package:thukit/water.dart' as water;

import '../../core/core.dart' hide ThudoColors, ThudoSurface, ThudoSurfaceTone;
import '../../data/app_storage_layout.dart';
import '../../state/campus_auth_controller.dart';
import '../../state/thukit_campus_life_extra_controller.dart';
import '../../state/thukit_client_provider.dart';
import '../../state/thukit_info_portal_controller.dart';
import '../overview/overview_theme.dart';
import '../overview/widgets/overview_components.dart'
    show ThudoSurface, ThudoSurfaceTone;

/// Best-effort local persistence for campus life conveniences (e.g. last used
/// library room applicant accNo and dorm water delivery number).
class _CampusLifeExtraPrefs {
  static const String _prefsRelativePath =
      'local/campus/campus_life_extra_prefs.json';
  static const String _legacyFileName = 'campus_life_extra_prefs.json';

  static String? _cachedAccNo;
  static String? _cachedWaterDeliveryNo;

  static Future<File?> _prefsFile() async {
    try {
      final layout = await AppStorageLayout.resolveDefault();
      if (layout == null) return null;
      final target = layout.resolveRelativeFile(_prefsRelativePath);
      final legacy = layout.resolveRelativeFile(_legacyFileName);
      if (!await target.exists() && await legacy.exists()) {
        try {
          await target.parent.create(recursive: true);
          await legacy.copy(target.path);
          try {
            await legacy.delete();
          } on Object {
            // Best-effort cleanup of migrated legacy root file.
          }
        } on Object {
          if (!await target.exists()) return legacy;
        }
      }
      return target;
    } on Object {
      return null;
    }
  }

  static Future<Map<String, dynamic>> _readAll() async {
    final file = await _prefsFile();
    if (file == null || !await file.exists()) return <String, dynamic>{};
    try {
      final decoded = jsonDecode(await file.readAsString());
      if (decoded is Map<String, dynamic>) return decoded;
    } on Object {
      // Ignore corrupt or unreadable cache.
    }
    return <String, dynamic>{};
  }

  static Future<void> _writeKey(String key, String value) async {
    final file = await _prefsFile();
    if (file == null) return;
    try {
      final data = await _readAll();
      data[key] = value;
      await file.parent.create(recursive: true);
      await file.writeAsString(jsonEncode(data));
    } on Object {
      // Ignore write failures in headless test environments.
    }
  }

  static Future<String?> loadAccNo() async {
    if (_cachedAccNo != null && _cachedAccNo!.isNotEmpty) return _cachedAccNo;
    final data = await _readAll();
    final raw = data['library_room_acc_no'];
    if (raw is String && raw.trim().isNotEmpty) {
      _cachedAccNo = raw.trim();
      return _cachedAccNo;
    }
    return null;
  }

  static Future<void> saveAccNo(String accNo) async {
    final trimmed = accNo.trim();
    if (trimmed.isEmpty) return;
    _cachedAccNo = trimmed;
    await _writeKey('library_room_acc_no', trimmed);
  }

  static Future<String?> loadWaterDeliveryNo() async {
    if (_cachedWaterDeliveryNo != null && _cachedWaterDeliveryNo!.isNotEmpty) {
      return _cachedWaterDeliveryNo;
    }
    final data = await _readAll();
    final raw = data['water_delivery_no'];
    if (raw is String && raw.trim().isNotEmpty) {
      _cachedWaterDeliveryNo = raw.trim();
      return _cachedWaterDeliveryNo;
    }
    return null;
  }

  static Future<void> saveWaterDeliveryNo(String deliveryNo) async {
    final trimmed = deliveryNo.trim();
    if (trimmed.isEmpty) return;
    _cachedWaterDeliveryNo = trimmed;
    await _writeKey('water_delivery_no', trimmed);
  }

  static void clearMemoryCache() {
    _cachedAccNo = null;
    _cachedWaterDeliveryNo = null;
  }
}

/// Clears in-memory campus life convenience preferences (e.g. during full local
/// data reset).
void clearCampusLifeExtraPrefsMemoryCache() =>
    _CampusLifeExtraPrefs.clearMemoryCache();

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
              initialIndex: widget.initialTabIndex.clamp(0, 4).toInt(),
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
                const ThudoTabItem(
                  label: '教室借用',
                  child: _ClassroomApplicationsTab(),
                ),
                const ThudoTabItem(
                  label: '历史评教',
                  child: _HistoryEvaluationsTab(),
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
    builder: (dialogContext) {
      final viewport = MediaQuery.sizeOf(dialogContext);
      final sheetWidth = (viewport.width * 0.78).clamp(400.0, 760.0);
      final sheetHeight = (viewport.height * 0.78).clamp(400.0, 680.0);
      return ThudoDialog(
        constraints: BoxConstraints(
          maxWidth: sheetWidth + 48,
          maxHeight: sheetHeight + 64,
        ),
        body: SizedBox(
          width: sheetWidth,
          height: sheetHeight,
          child: _ReserveBookDetailSheet(
            bookTitle: book.title,
            referenceId: referenceId,
          ),
        ),
      );
    },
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
        constraints: const BoxConstraints(maxWidth: 1440),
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
            const SizedBox(height: 8),
            ThudoFixedProgressSlot(
              active: searchState.isLoading && searchState.hasValue,
              borderRadius: BorderRadius.circular(999),
            ),
            const SizedBox(height: 6),
            searchState.when(
              skipLoadingOnRefresh: true,
              skipLoadingOnReload: true,
              loading: () => const ThudoListSkeleton(itemCount: 4),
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
                      child: Wrap(
                        spacing: 8,
                        runSpacing: 6,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          const ThudoStatusPill(
                            icon: Icons.library_books_outlined,
                            label: '馆藏教参',
                            tone: ThudoStatusTone.primary,
                            compact: true,
                          ),
                          Text(
                            '共 ${result.total} 条结果 · 第 ${result.page}/${result.pageCount} 页',
                            style: Theme.of(context).textTheme.bodySmall
                                ?.copyWith(
                                  color: colors.muted,
                                  fontFeatures: const [
                                    FontFeature.tabularFigures(),
                                  ],
                                ),
                          ),
                        ],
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
                        mainAxisAlignment: MainAxisAlignment.center,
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
                          const SizedBox(width: 10),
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
    final tokens = ThudoThemeExtension.of(context);
    final textTheme = Theme.of(context).textTheme;
    final hasCatalog = onTap != null;
    final coverColor = hasCatalog ? colors.primary : colors.muted;
    final metadataItems = <({IconData icon, String text, bool tabular})>[
      if (book.author.isNotEmpty)
        (icon: Icons.person_outline_rounded, text: '作者：${book.author}', tabular: false),
      if (book.publisher.isNotEmpty)
        (icon: Icons.apartment_outlined, text: '出版社：${book.publisher}', tabular: false),
      if (book.isbn.isNotEmpty)
        (icon: Icons.tag_rounded, text: 'ISBN：${book.isbn}', tabular: true),
    ];

    return ThudoSurface(
      onTap: onTap,
      leadingAccentColor: hasCatalog ? colors.primary : colors.borderStrong,
      padding: const EdgeInsets.fromLTRB(14, 11, 12, 11),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Skeuomorphic textbook cover with spine bevel
          Container(
            width: 38,
            height: 50,
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [
                  coverColor,
                  coverColor.withValues(alpha: 0.72),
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
                  color: coverColor.withValues(alpha: 0.22),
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
                      size: 18,
                      color: Colors.white,
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  book.title,
                  style: textTheme.titleSmall?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                ),
                const SizedBox(height: 4),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: [
                    if (hasCatalog)
                      const ThudoStatusPill(
                        icon: Icons.menu_book_rounded,
                        label: '查看章节',
                        tone: ThudoStatusTone.primary,
                        compact: true,
                      )
                    else
                      const ThudoStatusPill(
                        icon: Icons.block_outlined,
                        label: '暂无目录',
                        tone: ThudoStatusTone.neutral,
                        compact: true,
                      ),
                    ThudoStatusPill(
                      icon: hasCatalog
                          ? Icons.auto_stories_outlined
                          : Icons.inventory_2_outlined,
                      label: hasCatalog ? '电子目录' : '馆藏教参',
                      tone: hasCatalog
                          ? ThudoStatusTone.success
                          : ThudoStatusTone.neutral,
                      compact: true,
                    ),
                  ],
                ),
                if (metadataItems.isNotEmpty) ...[
                  const SizedBox(height: 7),
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 9,
                      vertical: 6,
                    ),
                    decoration: BoxDecoration(
                      color: tokens.surfaceSubtle,
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(
                        color: colors.border.withValues(alpha: 0.65),
                      ),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        for (var i = 0; i < metadataItems.length; i++) ...[
                          if (i > 0) const SizedBox(height: 2),
                          Row(
                            crossAxisAlignment: CrossAxisAlignment.center,
                            children: [
                              Icon(
                                metadataItems[i].icon,
                                size: 12,
                                color: colors.muted,
                              ),
                              const SizedBox(width: 5),
                              Expanded(
                                child: Text(
                                  metadataItems[i].text,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: textTheme.labelSmall?.copyWith(
                                    color: colors.muted,
                                    fontFeatures: metadataItems[i].tabular
                                        ? const [FontFeature.tabularFigures()]
                                        : null,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ],
                      ],
                    ),
                  ),
                ],
              ],
            ),
          ),
          if (hasCatalog) ...[
            const SizedBox(width: 8),
            Padding(
              padding: const EdgeInsets.only(top: 2),
              child: Icon(
                Icons.chevron_right_rounded,
                size: 20,
                color: colors.muted,
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _ReserveBookDetailSheet extends ConsumerStatefulWidget {
  const _ReserveBookDetailSheet({
    required this.bookTitle,
    required this.referenceId,
  });

  final String bookTitle;
  final String referenceId;

  @override
  ConsumerState<_ReserveBookDetailSheet> createState() =>
      _ReserveBookDetailSheetState();
}

class _ReserveBookDetailSheetState
    extends ConsumerState<_ReserveBookDetailSheet> {
  final TextEditingController _chapterSearchController =
      TextEditingController();
  String _chapterQuery = '';

  @override
  void dispose() {
    _chapterSearchController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final detailAsync = ref.watch(
      reserveBookDetailProvider(widget.referenceId),
    );
    final colors = ThudoColors.of(context);
    final textTheme = Theme.of(context).textTheme;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                detailAsync.value?.title.isNotEmpty == true
                    ? detailAsync.value!.title
                    : widget.bookTitle,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: textTheme.titleLarge,
              ),
            ),
            const SizedBox(width: 8),
            ThudoIconButton(
              key: const ValueKey('reserve-book-detail-close'),
              tooltip: '关闭',
              onPressed: () => Navigator.of(context).pop(),
              icon: const Icon(Icons.close_rounded, size: 20),
            ),
          ],
        ),
        const SizedBox(height: 8),
        Expanded(
          child: detailAsync.when(
            skipLoadingOnRefresh: true,
            skipLoadingOnReload: true,
            loading: () => const SingleChildScrollView(
              child: ThudoDetailDialogSkeleton(minHeight: 220, lineCount: 6),
            ),
            error: (error, _) => Center(
              child: _ErrorCard(
                message: campusLifeExtraErrorMessage(error),
                onRetry: () => ref.invalidate(
                  reserveBookDetailProvider(widget.referenceId),
                ),
              ),
            ),
            data: (detail) {
              final normalizedQuery = _chapterQuery.trim().toLowerCase();
              final filteredChapters = normalizedQuery.isEmpty
                  ? detail.chapters
                  : detail.chapters
                        .where(
                          (chapter) => chapter.title.toLowerCase().contains(
                            normalizedQuery,
                          ),
                        )
                        .toList(growable: false);

              return Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Wrap(
                    spacing: 8,
                    runSpacing: 6,
                    children: [
                      if (detail.author.isNotEmpty)
                        ThudoStatusPill(
                          icon: Icons.person_outline_rounded,
                          label: '作者：${detail.author}',
                          tone: ThudoStatusTone.neutral,
                          compact: true,
                        ),
                      if (detail.publisher.isNotEmpty)
                        ThudoStatusPill(
                          icon: Icons.apartment_outlined,
                          label: '出版社：${detail.publisher}',
                          tone: ThudoStatusTone.neutral,
                          compact: true,
                        ),
                      if (detail.version.isNotEmpty)
                        ThudoStatusPill(
                          label: '版次：${detail.version}',
                          tone: ThudoStatusTone.info,
                          compact: true,
                        ),
                      if (detail.volume.isNotEmpty)
                        ThudoStatusPill(
                          label: '卷册：${detail.volume}',
                          tone: ThudoStatusTone.primary,
                          compact: true,
                        ),
                      if (detail.isbn.isNotEmpty)
                        ThudoStatusPill(
                          icon: Icons.tag_rounded,
                          label: 'ISBN：${detail.isbn}',
                          tone: ThudoStatusTone.neutral,
                          compact: true,
                        ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      Text(
                        normalizedQuery.isEmpty
                            ? '章节目录（${detail.chapters.length}）'
                            : '章节目录（${filteredChapters.length} / ${detail.chapters.length}）',
                        style: textTheme.titleMedium?.copyWith(
                          fontFeatures: const [FontFeature.tabularFigures()],
                        ),
                      ),
                    ],
                  ),
                  if (detail.chapters.isNotEmpty) ...[
                    const SizedBox(height: 8),
                    ThudoTextField(
                      key: const ValueKey('reserve-book-chapter-search'),
                      controller: _chapterSearchController,
                      hint: '搜索章节名称…',
                      prefixIcon: const Icon(Icons.search_rounded, size: 18),
                      onChanged: (value) =>
                          setState(() => _chapterQuery = value),
                    ),
                  ],
                  const SizedBox(height: 10),
                  Expanded(
                    child: detail.chapters.isEmpty
                        ? const _StatusCard(
                            icon: Icons.list_alt_outlined,
                            title: '暂无章节目录',
                            subtitle: '该教参暂未提供可展示的章节列表。',
                          )
                        : filteredChapters.isEmpty
                        ? _StatusCard(
                            icon: Icons.search_off_rounded,
                            title: '未找到匹配的章节',
                            subtitle: '没有包含“${_chapterQuery.trim()}”的章节标题。',
                          )
                        : ListView.separated(
                            itemCount: filteredChapters.length,
                            separatorBuilder: (_, _) =>
                                const SizedBox(height: 8),
                            itemBuilder: (context, index) {
                              final chapter = filteredChapters[index];
                              final originalIndex =
                                  detail.chapters.indexOf(chapter) + 1;
                              return ThudoSurface(
                                tone: ThudoSurfaceTone.subtle,
                                leadingAccentColor: colors.primary.withValues(
                                  alpha: 0.55,
                                ),
                                padding: const EdgeInsets.fromLTRB(
                                  16,
                                  12,
                                  14,
                                  12,
                                ),
                                child: Row(
                                  children: [
                                    Text(
                                      '$originalIndex.',
                                      style: textTheme.labelMedium?.copyWith(
                                        color: colors.primary,
                                        fontWeight: FontWeight.w700,
                                        fontFeatures: const [
                                          FontFeature.tabularFigures(),
                                        ],
                                      ),
                                    ),
                                    const SizedBox(width: 10),
                                    Expanded(
                                      child: Text(
                                        chapter.title,
                                        style: textTheme.bodyMedium,
                                      ),
                                    ),
                                  ],
                                ),
                              );
                            },
                          ),
                  ),
                ],
              );
            },
          ),
        ),
      ],
    );
  }
}

class _LibraryRoomTab extends ConsumerWidget {
  const _LibraryRoomTab();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final recordsAsync = ref.watch(libraryRoomRecordsProvider);
    final catalogAsync = ref.watch(libraryRoomCatalogProvider);
    final textTheme = Theme.of(context).textTheme;

    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 1440),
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
              ThudoFixedProgressSlot(
                active:
                    (recordsAsync.isLoading && recordsAsync.hasValue) ||
                    (catalogAsync.isLoading && catalogAsync.hasValue),
                borderRadius: BorderRadius.circular(999),
              ),
              const SizedBox(height: 6),
              Text('我的预约记录', style: textTheme.titleMedium),
              const SizedBox(height: 10),
              recordsAsync.when(
                skipLoadingOnRefresh: true,
                skipLoadingOnReload: true,
                loading: () => const ThudoListSkeleton(itemCount: 2),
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
                  Expanded(
                    child: Text('可预约研讨间目录', style: textTheme.titleMedium),
                  ),
                  if (catalogAsync.value != null)
                    ThudoStatusPill(
                      icon: Icons.meeting_room_outlined,
                      label: '共 ${catalogAsync.value!.roomCount} 间',
                      tone: ThudoStatusTone.primary,
                      compact: true,
                    ),
                ],
              ),
              const SizedBox(height: 10),
              catalogAsync.when(
                skipLoadingOnRefresh: true,
                skipLoadingOnReload: true,
                loading: () => const ThudoListSkeleton(itemCount: 4),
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
                  final activeRecords = recordsAsync.value ?? const [];
                  return Column(
                    children: [
                      for (final kind in catalog.kinds) ...[
                        _LibraryRoomKindCard(
                          kind: kind,
                          records: activeRecords,
                        ),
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

int? _parseHhMmToMinutes(String raw) {
  final parts = raw.trim().split(':');
  if (parts.length < 2) return null;
  final hour = int.tryParse(parts[0]);
  final minute = int.tryParse(parts[1]);
  if (hour == null || minute == null) return null;
  return hour * 60 + minute;
}

String? _extractFloorTag(String roomName, String kindName) {
  final match = RegExp(
    r'(B?\d+\s*[层楼F]|[一二三四五六七八九十]+层|地下\d*层)',
  ).firstMatch('$roomName $kindName');
  return match?.group(1)?.replaceAll(RegExp(r'\s+'), '');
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
      if (context.mounted) {
        showThudoToast(context, '已取消 ${record.deviceName} 预约');
      }
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final colors = ThudoColors.of(context);
    final tokens = ThudoThemeExtension.of(context);
    final textTheme = Theme.of(context).textTheme;
    final memberNames = record.members
        .map((m) => m.name)
        .where((n) => n.isNotEmpty)
        .join('、');

    return ThudoSurface(
      leadingAccentColor: tokens.success,
      padding: const EdgeInsets.fromLTRB(18, 16, 16, 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              Icon(Icons.meeting_room_rounded, color: tokens.success, size: 20),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  record.deviceName,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              const ThudoStatusPill(
                icon: Icons.check_circle_outline_rounded,
                label: '已预约',
                tone: ThudoStatusTone.success,
                compact: true,
              ),
            ],
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              if (record.kindName.isNotEmpty)
                ThudoStatusPill(
                  icon: Icons.layers_outlined,
                  label: record.kindName,
                  tone: ThudoStatusTone.primary,
                  compact: true,
                ),
              if (record.members.isNotEmpty)
                ThudoStatusPill(
                  icon: Icons.group_outlined,
                  label: '${record.members.length} 人',
                  tone: ThudoStatusTone.neutral,
                  compact: true,
                ),
            ],
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              Icon(Icons.schedule_rounded, size: 15, color: colors.muted),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  '${record.date}  ${record.beginTime} - ${record.endTime}',
                  style: textTheme.bodyMedium?.copyWith(
                    color: colors.ink,
                    fontWeight: FontWeight.w600,
                    fontFeatures: const [FontFeature.tabularFigures()],
                  ),
                ),
              ),
            ],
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
  const _LibraryRoomKindCard({
    required this.kind,
    this.records = const [],
  });

  final library_room.LibraryRoomKind kind;
  final List<library_room.LibraryRoomRecord> records;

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
      if (context.mounted) {
        showThudoToast(
          context,
          '已提交 ${initialRoom?.name ?? kind.kindName} 研讨间预约，正在刷新记录',
        );
      }
    }
  }

  List<bool> _roomSlotAvailability(library_room.LibraryRoom room) {
    // 7 two-hour blocks spanning 08:00 - 22:00.
    const slotCount = 7;
    const startHour = 8;
    const blockMinutes = 120;
    final matchingRecords = records.where(
      (r) => r.deviceName.trim() == room.name.trim(),
    );
    return List<bool>.generate(slotCount, (index) {
      final slotStart = startHour * 60 + index * blockMinutes;
      final slotEnd = slotStart + blockMinutes;
      for (final record in matchingRecords) {
        final begin = _parseHhMmToMinutes(record.beginTime);
        final end = _parseHhMmToMinutes(record.endTime);
        if (begin != null && end != null && begin < slotEnd && end > slotStart) {
          return false;
        }
      }
      return true;
    }, growable: false);
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final isDark = theme.brightness == Brightness.dark;
    final colors = ThudoColors.of(context);
    final tokens = ThudoThemeExtension.of(context);
    final textTheme = theme.textTheme;
    final mutedSlotColor = scheme.outlineVariant.withValues(
      alpha: isDark ? 0.45 : 0.65,
    );
    final kindFloor = _extractFloorTag('', kind.kindName);

    return ThudoSurface(
      leadingAccentColor: tokens.success,
      padding: const EdgeInsets.fromLTRB(18, 16, 16, 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Wrap(
            spacing: 6,
            runSpacing: 6,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Text(
                kind.kindName,
                style: textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.w600,
                ),
              ),
              ThudoStatusPill(
                icon: Icons.meeting_room_outlined,
                label: '${kind.rooms.length} 间',
                tone: ThudoStatusTone.primary,
                compact: true,
              ),
              if (kindFloor != null)
                ThudoStatusPill(
                  icon: Icons.layers_outlined,
                  label: kindFloor,
                  tone: ThudoStatusTone.neutral,
                  compact: true,
                ),
            ],
          ),
          const SizedBox(height: 10),
          Wrap(
            spacing: 8,
            runSpacing: 6,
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
                  url: CampusWebViewRegistry.libraryStudyRoomUrl,
                  subtitle: '图书馆空间预约系统',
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
          const SizedBox(height: 12),
          LayoutBuilder(
            builder: (context, constraints) {
              const spacing = 10.0;
              final maxWidth = constraints.maxWidth;
              final columns = maxWidth >= 780
                  ? 3
                  : maxWidth >= 460
                  ? 2
                  : 1;
              final cardWidth = (maxWidth - spacing * (columns - 1)) / columns;

              return Wrap(
                spacing: spacing,
                runSpacing: spacing,
                children: [
                  for (final room in kind.rooms)
                    Builder(
                      builder: (context) {
                        final slots = _roomSlotAvailability(room);
                        final availableCount = slots.where((ok) => ok).length;
                        final hasAvailable = availableCount > 0;
                        final roomFloor = _extractFloorTag(room.name, '');

                        return SizedBox(
                          width: cardWidth,
                          child: ThudoSurface(
                            tone: ThudoSurfaceTone.subtle,
                            radius: 14,
                            leadingAccentColor: hasAvailable
                                ? tokens.success
                                : mutedSlotColor,
                            leadingAccentWidth: 3,
                            padding: const EdgeInsets.fromLTRB(14, 12, 12, 12),
                            onTap: () => _openNativeReserve(
                              context,
                              ref,
                              initialRoom: room,
                            ),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Row(
                                  children: [
                                    Expanded(
                                      child: Text(
                                        room.name,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: textTheme.bodyMedium?.copyWith(
                                          fontWeight: FontWeight.w600,
                                          color: colors.ink,
                                        ),
                                      ),
                                    ),
                                    const SizedBox(width: 6),
                                    ThudoStatusPill(
                                      icon: hasAvailable
                                          ? Icons.check_circle_rounded
                                          : Icons.event_busy_outlined,
                                      label: hasAvailable ? '可预约' : '已约满',
                                      tone: hasAvailable
                                          ? ThudoStatusTone.success
                                          : ThudoStatusTone.neutral,
                                      compact: true,
                                    ),
                                  ],
                                ),
                                const SizedBox(height: 8),
                                ThudoSegmentedBar(
                                  height: 6,
                                  gap: 2,
                                  borderRadius: 3,
                                  segments: [
                                    for (final available in slots)
                                      ThudoSegment(
                                        value: 1,
                                        color: available
                                            ? tokens.success
                                            : mutedSlotColor,
                                      ),
                                  ],
                                ),
                                const SizedBox(height: 4),
                                Row(
                                  mainAxisAlignment:
                                      MainAxisAlignment.spaceBetween,
                                  children: [
                                    Text(
                                      '08:00',
                                      style: textTheme.labelSmall?.copyWith(
                                        color: colors.muted,
                                        fontSize: 10,
                                        fontFeatures: const [
                                          FontFeature.tabularFigures(),
                                        ],
                                      ),
                                    ),
                                    Text(
                                      '08:00–22:00',
                                      style: textTheme.labelSmall?.copyWith(
                                        color: colors.muted,
                                        fontSize: 10,
                                        fontFeatures: const [
                                          FontFeature.tabularFigures(),
                                        ],
                                      ),
                                    ),
                                    Text(
                                      '22:00',
                                      style: textTheme.labelSmall?.copyWith(
                                        color: colors.muted,
                                        fontSize: 10,
                                        fontFeatures: const [
                                          FontFeature.tabularFigures(),
                                        ],
                                      ),
                                    ),
                                  ],
                                ),
                                const SizedBox(height: 8),
                                Wrap(
                                  spacing: 6,
                                  runSpacing: 4,
                                  children: [
                                    if (roomFloor != null)
                                      ThudoStatusPill(
                                        icon: Icons.layers_outlined,
                                        label: roomFloor,
                                        tone: ThudoStatusTone.neutral,
                                        compact: true,
                                      ),
                                    ThudoStatusPill(
                                      icon: Icons.timelapse_rounded,
                                      label:
                                          '最短预约 ${room.minReserveMinutes} 分钟',
                                      tone: ThudoStatusTone.neutral,
                                      compact: true,
                                    ),
                                  ],
                                ),
                              ],
                            ),
                          ),
                        );
                      },
                    ),
                ],
              );
            },
          ),
        ],
      ),
    );
  }
}

class _WaterTab extends ConsumerStatefulWidget {
  const _WaterTab({required this.deliveryController});

  final TextEditingController deliveryController;

  @override
  ConsumerState<_WaterTab> createState() => _WaterTabState();
}

class _WaterTabState extends ConsumerState<_WaterTab> {
  String? _selectedBrandKey;
  String? _rememberedDeliveryNo;

  @override
  void initState() {
    super.initState();
    unawaited(_restoreRememberedDeliveryNo());
  }

  Future<void> _restoreRememberedDeliveryNo() async {
    final saved = await _CampusLifeExtraPrefs.loadWaterDeliveryNo();
    if (!mounted || saved == null || saved.isEmpty) return;
    setState(() {
      _rememberedDeliveryNo = saved;
      if (widget.deliveryController.text.trim().isEmpty) {
        widget.deliveryController.text = saved;
      }
    });
  }

  void _submit() {
    final raw = widget.deliveryController.text.trim();
    if (raw.isNotEmpty) {
      unawaited(_CampusLifeExtraPrefs.saveWaterDeliveryNo(raw));
      if (_rememberedDeliveryNo != raw) {
        setState(() => _rememberedDeliveryNo = raw);
      }
    }
    ref.read(waterUserLookupProvider.notifier).lookup(widget.deliveryController.text);
  }

  @override
  Widget build(BuildContext context) {
    final userAsync = ref.watch(waterUserLookupProvider);
    final brandsAsync = ref.watch(waterBrandsProvider);
    final controller = ref.read(waterUserLookupProvider.notifier);
    final colors = ThudoColors.of(context);
    final tokens = ThudoThemeExtension.of(context);
    final textTheme = Theme.of(context).textTheme;
    final activeDeliveryId = widget.deliveryController.text.trim().isNotEmpty
        ? widget.deliveryController.text.trim()
        : (_rememberedDeliveryNo ?? '');

    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 1440),
        child: ListView(
          padding: const EdgeInsets.fromLTRB(20, 18, 20, 32),
          children: [
            Wrap(
              spacing: 8,
              runSpacing: 6,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                Text('配送号查询', style: textTheme.titleMedium),
                if (_rememberedDeliveryNo != null &&
                    _rememberedDeliveryNo!.isNotEmpty)
                  const ThudoStatusPill(
                    icon: Icons.bookmark_added_outlined,
                    label: '已记住最近配送号',
                    tone: ThudoStatusTone.primary,
                    compact: true,
                  ),
              ],
            ),
            const SizedBox(height: 10),
            ThudoSurface(
              padding: const EdgeInsets.all(16),
              child: Row(
                children: [
                  Expanded(
                    child: ThudoTextField(
                      key: const Key('water_delivery_field'),
                      controller: widget.deliveryController,
                      textInputAction: TextInputAction.search,
                      onSubmitted: (_) => _submit(),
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
                    onPress: _submit,
                    prefix: const Icon(Icons.search_rounded, size: 16),
                    child: const Text('查询'),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 6),
            ThudoFixedProgressSlot(
              active: userAsync.isLoading && userAsync.hasValue,
              borderRadius: BorderRadius.circular(999),
            ),
            const SizedBox(height: 6),
            userAsync.when(
              skipLoadingOnRefresh: true,
              skipLoadingOnReload: true,
              loading: () => const ThudoMetricGridSkeleton(
                metricCount: 2,
                listItemCount: 1,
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
                  leadingAccentColor: tokens.info,
                  padding: const EdgeInsets.fromLTRB(18, 16, 16, 16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Icon(
                            Icons.verified_user_outlined,
                            color: tokens.info,
                            size: 20,
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              '配送登记信息',
                              style: textTheme.titleMedium?.copyWith(
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                          const ThudoStatusPill(
                            icon: Icons.check_circle_outline_rounded,
                            label: '已登记',
                            tone: ThudoStatusTone.success,
                            compact: true,
                          ),
                        ],
                      ),
                      const SizedBox(height: 10),
                      Container(
                        width: double.infinity,
                        padding: const EdgeInsets.symmetric(
                          horizontal: 14,
                          vertical: 11,
                        ),
                        decoration: BoxDecoration(
                          color: colors.primarySoft.withValues(alpha: 0.45),
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(
                            color: colors.primary.withValues(alpha: 0.22),
                          ),
                        ),
                        child: Wrap(
                          alignment: WrapAlignment.spaceBetween,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          spacing: 12,
                          runSpacing: 8,
                          children: [
                            Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Text(
                                  activeDeliveryId.isNotEmpty ? '配送号' : '登记户名',
                                  style: textTheme.labelSmall?.copyWith(
                                    color: colors.primary,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                                const SizedBox(height: 2),
                                Text(
                                  activeDeliveryId.isNotEmpty
                                      ? activeDeliveryId
                                      : user.name,
                                  style: textTheme.headlineSmall?.copyWith(
                                    color: colors.ink,
                                    fontWeight: FontWeight.w800,
                                    letterSpacing: -0.3,
                                    fontFeatures: const [
                                      FontFeature.tabularFigures(),
                                    ],
                                  ),
                                ),
                              ],
                            ),
                            const ThudoStatusPill(
                              icon: Icons.water_drop_outlined,
                              label: '水站档案',
                              tone: ThudoStatusTone.info,
                              compact: true,
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 10),
                      Container(
                        width: double.infinity,
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 10,
                        ),
                        decoration: BoxDecoration(
                          color: tokens.surfaceSubtle,
                          borderRadius: BorderRadius.circular(10),
                          border: Border.all(
                            color: colors.border.withValues(alpha: 0.7),
                          ),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              crossAxisAlignment: CrossAxisAlignment.center,
                              children: [
                                Container(
                                  width: 24,
                                  height: 24,
                                  decoration: BoxDecoration(
                                    color: colors.primarySoft,
                                    borderRadius: BorderRadius.circular(7),
                                  ),
                                  child: Icon(
                                    Icons.badge_outlined,
                                    size: 14,
                                    color: colors.primary,
                                  ),
                                ),
                                const SizedBox(width: 9),
                                Expanded(
                                  child: Text(
                                    '户名：${user.name}',
                                    style: textTheme.bodyMedium?.copyWith(
                                      color: colors.ink,
                                      fontWeight: FontWeight.w600,
                                      fontFeatures: const [
                                        FontFeature.tabularFigures(),
                                      ],
                                    ),
                                  ),
                                ),
                              ],
                            ),
                            Padding(
                              padding: const EdgeInsets.symmetric(vertical: 7),
                              child: Divider(
                                height: 1,
                                thickness: 0.6,
                                color: colors.border.withValues(alpha: 0.65),
                              ),
                            ),
                            Row(
                              crossAxisAlignment: CrossAxisAlignment.center,
                              children: [
                                Container(
                                  width: 24,
                                  height: 24,
                                  decoration: BoxDecoration(
                                    color: colors.primarySoft,
                                    borderRadius: BorderRadius.circular(7),
                                  ),
                                  child: Icon(
                                    Icons.location_on_outlined,
                                    size: 14,
                                    color: colors.primary,
                                  ),
                                ),
                                const SizedBox(width: 9),
                                Expanded(
                                  child: Text(
                                    '配送地址：${user.address}',
                                    style: textTheme.bodyMedium?.copyWith(
                                      color: colors.ink,
                                      fontWeight: FontWeight.w500,
                                      fontFeatures: const [
                                        FontFeature.tabularFigures(),
                                      ],
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                );
              },
            ),
            const SizedBox(height: 20),
            Wrap(
              spacing: 8,
              runSpacing: 6,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                Text('可选水品', style: textTheme.titleMedium),
                if (brandsAsync.value != null && brandsAsync.value!.isNotEmpty)
                  ThudoStatusPill(
                    icon: Icons.water_drop_outlined,
                    label: '${brandsAsync.value!.length} 种可选',
                    tone: ThudoStatusTone.info,
                    compact: true,
                  ),
                Text(
                  '点击选择常用品牌',
                  style: textTheme.bodySmall?.copyWith(color: colors.muted),
                ),
              ],
            ),
            const SizedBox(height: 6),
            ThudoFixedProgressSlot(
              active: brandsAsync.isLoading && brandsAsync.hasValue,
              borderRadius: BorderRadius.circular(999),
            ),
            const SizedBox(height: 4),
            brandsAsync.when(
              skipLoadingOnRefresh: true,
              skipLoadingOnReload: true,
              loading: () => const ThudoMetricGridSkeleton(
                metricCount: 3,
                listItemCount: 0,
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
                final selectedKey = _selectedBrandKey ?? brands.first.key;
                return Wrap(
                  spacing: 10,
                  runSpacing: 10,
                  children: [
                    for (final brand in brands)
                      _WaterBrandCard(
                        brand: brand,
                        selected: brand.key == selectedKey,
                        onTap: () => setState(() => _selectedBrandKey = brand.key),
                      ),
                  ],
                );
              },
            ),
            const SizedBox(height: 20),
            _WaterOrderingGuideCard(
              deliveryId: widget.deliveryController.text.trim(),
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
      leadingAccentColor: colors.primary,
      padding: const EdgeInsets.fromLTRB(18, 16, 16, 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Icon(
                Icons.info_outline_rounded,
                color: colors.primary,
                size: 20,
              ),
              const SizedBox(width: 8),
              Text('订水指引', style: textTheme.titleMedium),
              const SizedBox(width: 8),
              const ThudoStatusPill(
                icon: Icons.local_shipping_outlined,
                label: '配送说明',
                tone: ThudoStatusTone.info,
                compact: true,
              ),
            ],
          ),
          if (hasCopyableInfo) ...[
            const SizedBox(height: 10),
            Align(
              alignment: Alignment.centerLeft,
              child: _foruiButton(
                context,
                key: const ValueKey('dorm-water-copy-info'),
                variant: FButtonVariant.ghost,
                size: FButtonSizeVariant.sm,
                onPress: () => _copyInfo(context),
                prefix: const Icon(Icons.copy_rounded, size: 16),
                child: const Text('复制配送信息'),
              ),
            ),
          ],
          const SizedBox(height: 10),
          LayoutBuilder(
            builder: (context, constraints) {
              const steps = <({String title, String detail})>[
                (
                  title: '核对配送号',
                  detail: '输入宿舍水站配送号，确认登记户名与地址。',
                ),
                (
                  title: '确认水品品牌',
                  detail: '从上方可选水品列表挑选常用桶装水品牌。',
                ),
                (
                  title: '提交配送单',
                  detail: '复制信息后在紫荆水站官方小程序或楼内水站下单。',
                ),
              ];
              final isWide = constraints.maxWidth >= 560;
              Widget buildStep(int index) {
                final step = steps[index];
                return Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 8,
                  ),
                  decoration: BoxDecoration(
                    color: colors.surfaceSubtle,
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(
                      color: colors.border.withValues(alpha: 0.65),
                    ),
                  ),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Container(
                        width: 20,
                        height: 20,
                        alignment: Alignment.center,
                        decoration: BoxDecoration(
                          color: colors.primary,
                          shape: BoxShape.circle,
                        ),
                        child: Text(
                          '${index + 1}',
                          style: textTheme.labelSmall?.copyWith(
                            color: Colors.white,
                            fontWeight: FontWeight.w700,
                            fontFeatures: const [FontFeature.tabularFigures()],
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(
                              step.title,
                              style: textTheme.labelLarge?.copyWith(
                                color: colors.ink,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              step.detail,
                              style: textTheme.labelSmall?.copyWith(
                                color: colors.muted,
                                height: 1.4,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                );
              }

              if (isWide) {
                return IntrinsicHeight(
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      for (var i = 0; i < steps.length; i++) ...[
                        if (i > 0)
                          Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 4),
                            child: Center(
                              child: Icon(
                                Icons.chevron_right_rounded,
                                size: 16,
                                color: colors.muted,
                              ),
                            ),
                          ),
                        Expanded(child: buildStep(i)),
                      ],
                    ],
                  ),
                );
              }
              return Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  for (var i = 0; i < steps.length; i++) ...[
                    if (i > 0) const SizedBox(height: 6),
                    buildStep(i),
                  ],
                ],
              );
            },
          ),
        ],
      ),
    );
  }
}

class _WaterBrandCard extends StatelessWidget {
  const _WaterBrandCard({
    required this.brand,
    required this.selected,
    required this.onTap,
  });

  final water.WaterBrandOption brand;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colors = ThudoColors.of(context);
    final textTheme = Theme.of(context).textTheme;
    return SizedBox(
      width: 196,
      child: AnimatedContainer(
        key: ValueKey('water-brand-card-${brand.key}'),
        duration: ThudoMotion.durationOf(context, ThudoMotion.fast),
        curve: ThudoMotion.standard,
        decoration: BoxDecoration(
          color: selected ? colors.surfaceSubtle : colors.surface,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(
            color: selected ? colors.primary : colors.border,
            width: selected ? 1.5 : 1,
          ),
        ),
        child: Material(
          type: MaterialType.transparency,
          child: InkWell(
            onTap: onTap,
            borderRadius: BorderRadius.circular(14),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(14, 12, 12, 12),
              child: Row(
                children: [
                  AnimatedContainer(
                    duration: ThudoMotion.durationOf(context, ThudoMotion.fast),
                    curve: ThudoMotion.standard,
                    width: 34,
                    height: 34,
                    decoration: BoxDecoration(
                      color: selected
                          ? colors.primary.withValues(alpha: 0.14)
                          : colors.surfaceSubtle,
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Icon(
                      Icons.water_drop_rounded,
                      size: 18,
                      color: selected ? colors.primary : colors.muted,
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          brand.label,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: textTheme.bodyMedium?.copyWith(
                            color: colors.ink,
                            fontWeight: selected
                                ? FontWeight.w700
                                : FontWeight.w500,
                          ),
                        ),
                        const SizedBox(height: 4),
                        ThudoStatusPill(
                          label: selected ? '已选常用水品' : '点击选择',
                          tone: selected
                              ? ThudoStatusTone.primary
                              : ThudoStatusTone.neutral,
                          compact: true,
                        ),
                      ],
                    ),
                  ),
                  if (selected) ...[
                    const SizedBox(width: 4),
                    Icon(
                      Icons.check_circle_rounded,
                      size: 16,
                      color: colors.primary,
                    ),
                  ],
                ],
              ),
            ),
          ),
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
  });

  final IconData icon;
  final String title;
  final String? subtitle;

  @override
  Widget build(BuildContext context) {
    final colors = ThudoColors.of(context);
    return ThudoSurface(
      padding: const EdgeInsets.all(22),
      child: Column(
        children: [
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
  var _submitting = false;
  String? _errorText;

  Future<void> _submitCancel() async {
    if (_submitting) return;
    setState(() {
      _submitting = true;
      _errorText = null;
    });
    try {
      final record = widget.record;
      final resolvedUuid = record.name.trim().isNotEmpty
          ? record.name.trim()
          : '${record.deviceName}_${record.date}_${record.beginTime}';
      await ref.read(libraryRoomActionsProvider).cancelRoomReservation(
        uuid: resolvedUuid,
      );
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
    final colors = ThudoColors.of(context);
    final textTheme = Theme.of(context).textTheme;
    return ThudoDialog(
      title: const Text('取消研读间预约'),
      body: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            '取消后将释放该时段，操作不可撤销，请确认以下预约信息：',
            style: textTheme.bodySmall?.copyWith(color: colors.muted),
          ),
          const SizedBox(height: 12),
          ThudoSurface(
            tone: ThudoSurfaceTone.subtle,
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Icon(
                      Icons.meeting_room_outlined,
                      size: 18,
                      color: colors.primary,
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        record.deviceName,
                        style: textTheme.titleSmall?.copyWith(
                          color: colors.ink,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                Row(
                  children: [
                    Icon(
                      Icons.calendar_today_outlined,
                      size: 15,
                      color: colors.muted,
                    ),
                    const SizedBox(width: 6),
                    Text(
                      record.date,
                      style: textTheme.bodySmall?.copyWith(color: colors.ink),
                    ),
                    const SizedBox(width: 14),
                    Icon(
                      Icons.schedule_outlined,
                      size: 15,
                      color: colors.muted,
                    ),
                    const SizedBox(width: 6),
                    Text(
                      '${record.beginTime} - ${record.endTime}',
                      style: textTheme.bodySmall?.copyWith(color: colors.ink),
                    ),
                  ],
                ),
                if (record.name.trim().isNotEmpty) ...[
                  const SizedBox(height: 6),
                  Text(
                    '预约主题：${record.name.trim()}',
                    style: textTheme.labelSmall?.copyWith(color: colors.muted),
                  ),
                ],
              ],
            ),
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
        ThudoButton(
          key: const ValueKey('library-room-cancel-confirm'),
          variant: FButtonVariant.destructive,
          size: FButtonSizeVariant.sm,
          loading: _submitting,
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
  bool _hasRememberedAccNo = false;
  bool _editingAccNo = false;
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
    unawaited(_restoreRememberedAccNo());
  }

  Future<void> _restoreRememberedAccNo() async {
    final saved = await _CampusLifeExtraPrefs.loadAccNo();
    final fallbackUserId = ref.read(infoUserProfileProvider).value?.userId.trim();
    final effective = (saved != null && saved.isNotEmpty)
        ? saved
        : (fallbackUserId != null && fallbackUserId.isNotEmpty
            ? fallbackUserId
            : null);
    if (!mounted || effective == null) return;
    setState(() {
      _hasRememberedAccNo = saved != null && saved.isNotEmpty;
      if (_applicantAccNoController.text.trim().isEmpty) {
        _applicantAccNoController.text = effective;
      }
    });
  }

  String _minutesToSlot(int totalMinutes) {
    final clamped = totalMinutes.clamp(8 * 60, 22 * 60);
    final hh = (clamped ~/ 60).toString().padLeft(2, '0');
    final mm = (clamped % 60).toString().padLeft(2, '0');
    final formatted = '$hh:$mm';
    return _timeSlots.contains(formatted) ? formatted : _timeSlots.last;
  }

  void _applyDurationHours(int hours) {
    final startMin = _slotMinutes(_beginTime);
    final targetEnd = _minutesToSlot(startMin + hours * 60);
    setState(() => _endTime = targetEnd);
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
      final dateStr = _formatDate(_selectedDate);
      final memo = _memoController.text.trim();
      await ref.read(libraryRoomActionsProvider).bookRoom(
        deviceId: _selectedRoom.deviceId,
        applicantAccNo: applicantAccNo,
        beginTime: '$dateStr $_beginTime',
        endTime: '$dateStr $_endTime',
        topic: topic,
        memo: memo.isEmpty ? null : memo,
        memberAccNos: memberAccNos,
      );
      await _CampusLifeExtraPrefs.saveAccNo(applicantText);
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
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final quickDates = <({String keyId, String label, DateTime date})>[
      (keyId: 'today', label: '今天', date: today),
      (keyId: 'tomorrow', label: '明天', date: today.add(const Duration(days: 1))),
      (keyId: 'day-after', label: '后天', date: today.add(const Duration(days: 2))),
    ];
    final dialogWidth =
        (MediaQuery.sizeOf(context).width * 0.72).clamp(400.0, 500.0);
    return ThudoDialog(
      title: Text('原生预约 · ${widget.kind.kindName}'),
      body: SizedBox(
        width: dialogWidth,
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
              const SizedBox(height: 8),
              Text(
                '快捷日期',
                style: Theme.of(context).textTheme.labelMedium?.copyWith(
                  color: ThudoColors.of(context).muted,
                ),
              ),
              const SizedBox(height: 6),
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: [
                  for (final option in quickDates)
                    ThudoFilterPill(
                      key: ValueKey('library-room-date-${option.keyId}'),
                      label: option.label,
                      selected: _formatDate(_selectedDate) ==
                          _formatDate(option.date),
                      expand: false,
                      onPressed: _submitting
                          ? null
                          : () => setState(() => _selectedDate = option.date),
                    ),
                ],
              ),
              const SizedBox(height: 12),
              Text(
                '快捷时长',
                style: Theme.of(context).textTheme.labelMedium?.copyWith(
                  color: ThudoColors.of(context).muted,
                ),
              ),
              const SizedBox(height: 6),
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: [
                  for (final hours in const [1, 2, 3])
                    ThudoFilterPill(
                      key: ValueKey('library-room-duration-${hours}h'),
                      label: '$hours 小时',
                      selected:
                          _slotMinutes(_endTime) - _slotMinutes(_beginTime) ==
                          hours * 60,
                      expand: false,
                      onPressed: _submitting
                          ? null
                          : () => _applyDurationHours(hours),
                    ),
                ],
              ),
              const SizedBox(height: 10),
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
                                final prevDuration =
                                    (_slotMinutes(_endTime) -
                                            _slotMinutes(_beginTime))
                                        .clamp(60, 180);
                                setState(() {
                                  _beginTime = value;
                                  _endTime = _minutesToSlot(
                                    _slotMinutes(value) + prevDuration,
                                  );
                                });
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
              if (_hasRememberedAccNo && !_editingAccNo)
                ThudoSurface(
                  tone: ThudoSurfaceTone.subtle,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 10,
                  ),
                  child: Row(
                    children: [
                      Icon(
                        Icons.verified_user_outlined,
                        size: 16,
                        color: ThudoColors.of(context).primary,
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          '已自动回填申请人账号编号：${_applicantAccNoController.text.trim()}',
                          style: Theme.of(context).textTheme.bodySmall,
                        ),
                      ),
                      _foruiButton(
                        context,
                        variant: FButtonVariant.ghost,
                        size: FButtonSizeVariant.sm,
                        onPress: _submitting
                            ? null
                            : () => setState(() => _editingAccNo = true),
                        child: const Text('修改'),
                      ),
                    ],
                  ),
                )
              else ...[
                ThudoTextField(
                  key: const ValueKey('library-room-reserve-applicant'),
                  controller: _applicantAccNoController,
                  enabled: !_submitting,
                  keyboardType: TextInputType.number,
                  label: const Text('申请人图书馆账号编号'),
                  hint: '纯数字编号，首次填写后将自动记住',
                ),
                const SizedBox(height: 4),
                Text(
                  '提示：可在图书馆研讨间系统个人中心查看纯数字账号编号，提交后下次将自动回填。',
                  style: Theme.of(context).textTheme.labelSmall?.copyWith(
                    color: ThudoColors.of(context).muted,
                  ),
                ),
              ],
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
        ThudoButton(
          key: const ValueKey('library-room-reserve-confirm'),
          variant: FButtonVariant.primary,
          size: FButtonSizeVariant.sm,
          loading: _submitting,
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

// ---------------------------------------------------------------------------
// Tab 4: 我的教室借用申请
// ---------------------------------------------------------------------------

final infoMeetingRoomsProvider =
    FutureProvider.autoDispose<InfoMeetingRoomList>((ref) async {
      final client = await ref.watch(thuKitClientProvider.future);
      return client.infoPortal.infoMeetingRooms();
    });

class _ClassroomApplicationsTab extends ConsumerWidget {
  const _ClassroomApplicationsTab();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final appsAsync = ref.watch(classroomMyApplicationsProvider);
    final textTheme = Theme.of(context).textTheme;
    final rawList = appsAsync.value?['applications'];
    final applications = rawList is List
        ? rawList.whereType<Map<String, dynamic>>().toList(growable: false)
        : const <Map<String, dynamic>>[];

    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 1440),
        child: RefreshIndicator(
          onRefresh: () async {
            ref.invalidate(classroomMyApplicationsProvider);
            ref.invalidate(infoMeetingRoomsProvider);
            try {
              await Future.wait<void>([
                ref.read(classroomMyApplicationsProvider.future),
                ref.read(infoMeetingRoomsProvider.future),
              ]);
            } on Object {
              // Error state is rendered by the provider watchers.
            }
          },
          child: ListView(
            key: const ValueKey('campus-life-classroom-applications-list'),
            physics: const AlwaysScrollableScrollPhysics(),
            padding: const EdgeInsets.fromLTRB(20, 18, 20, 32),
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text('我的教室借用申请', style: textTheme.titleMedium),
                  ),
                  if (appsAsync.hasValue)
                    ThudoStatusPill(
                      icon: Icons.meeting_room_outlined,
                      label: '共 ${applications.length} 条',
                      tone: ThudoStatusTone.primary,
                      compact: true,
                    ),
                ],
              ),
              const SizedBox(height: 6),
              ThudoFixedProgressSlot(
                active: appsAsync.isLoading && appsAsync.hasValue,
                borderRadius: BorderRadius.circular(999),
              ),
              const SizedBox(height: 4),
              appsAsync.when(
                skipLoadingOnRefresh: true,
                skipLoadingOnReload: true,
                loading: () => const ThudoListSkeleton(itemCount: 4),
                error: (error, _) => _ErrorCard(
                  message: campusLifeExtraErrorMessage(error),
                  onRetry: () => ref.invalidate(classroomMyApplicationsProvider),
                ),
                data: (_) {
                  if (applications.isEmpty) {
                    return const _StatusCard(
                      icon: Icons.event_available_outlined,
                      title: '暂无教室借用申请记录',
                      subtitle: '下拉可刷新最新审批状态。',
                    );
                  }
                  return Column(
                    children: [
                      for (final app in applications) ...[
                        _ClassroomApplicationCard(application: app),
                        const SizedBox(height: 10),
                      ],
                    ],
                  );
                },
              ),
              const SizedBox(height: 20),
              const ThudoDivider(),
              const SizedBox(height: 16),
              const _InfoMeetingRoomsSection(),
            ],
          ),
        ),
      ),
    );
  }
}

class _InfoMeetingRoomsSection extends ConsumerWidget {
  const _InfoMeetingRoomsSection();

  Future<void> _openBookingWebView(BuildContext context) async {
    final url = await CampusWebViewRegistry.resolveHighRiskUrl(
      CampusWebViewRegistry.flowInfoMeetingRoomBooking,
      fallbackUrl: CampusWebViewRegistry.meetingRoomBookingUrl,
    );
    if (!context.mounted) return;
    await openAuthenticatedWebView(
      context,
      title: '会议室预定',
      url: url,
      subtitle: 'INFO 校内会议室预订',
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final roomsAsync = ref.watch(infoMeetingRoomsProvider);
    final textTheme = Theme.of(context).textTheme;
    final roomList = roomsAsync.value;
    final rooms = roomList?.rooms ?? const <InfoMeetingRoom>[];
    final totalCount = roomList?.total ?? rooms.length;

    return Column(
      key: const ValueKey('info-meeting-rooms-section'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Wrap(
          spacing: 8,
          runSpacing: 8,
          crossAxisAlignment: WrapCrossAlignment.center,
          alignment: WrapAlignment.spaceBetween,
          children: [
            Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text('校内会议室查询（只读）', style: textTheme.titleMedium),
                if (roomsAsync.hasValue) ...[
                  const SizedBox(width: 8),
                  ThudoStatusPill(
                    icon: Icons.meeting_room_rounded,
                    label: '共 $totalCount 间',
                    tone: ThudoStatusTone.info,
                    compact: true,
                  ),
                ],
              ],
            ),
            _foruiButton(
              context,
              key: const ValueKey('info-meeting-rooms-booking-button'),
              variant: FButtonVariant.outline,
              size: FButtonSizeVariant.sm,
              onPress: () => unawaited(_openBookingWebView(context)),
              prefix: const Icon(Icons.open_in_new_rounded, size: 15),
              child: const Text('前往预订（WebView）'),
            ),
          ],
        ),
        const SizedBox(height: 6),
        ThudoFixedProgressSlot(
          active: roomsAsync.isLoading && roomsAsync.hasValue,
          borderRadius: BorderRadius.circular(999),
        ),
        const SizedBox(height: 4),
        roomsAsync.when(
          skipLoadingOnRefresh: true,
          skipLoadingOnReload: true,
          loading: () => const ThudoListSkeleton(itemCount: 3, dense: true),
          error: (error, _) => _ErrorCard(
            message: campusLifeExtraErrorMessage(error),
            onRetry: () => ref.invalidate(infoMeetingRoomsProvider),
          ),
          data: (_) {
            if (rooms.isEmpty) {
              return const _StatusCard(
                icon: Icons.meeting_room_outlined,
                title: '暂无可查询的校内会议室',
                subtitle: '点击上方「前往预订（WebView）」可进入官方会议室预订系统。',
              );
            }
            return Column(
              children: [
                for (final room in rooms) ...[
                  _InfoMeetingRoomCard(room: room),
                  const SizedBox(height: 10),
                ],
              ],
            );
          },
        ),
      ],
    );
  }
}

class _InfoMeetingRoomCard extends StatelessWidget {
  const _InfoMeetingRoomCard({required this.room});

  final InfoMeetingRoom room;

  @override
  Widget build(BuildContext context) {
    final colors = ThudoColors.of(context);
    final textTheme = Theme.of(context).textTheme;
    final name = room.name.trim().isEmpty ? '未命名会议室' : room.name.trim();
    final location = room.buildingOrLocation?.trim() ?? '';
    final department = room.department?.trim() ?? '';
    final status = room.status?.trim() ?? '';
    final contact = room.contact?.trim() ?? '';
    final remark = room.remark?.trim() ?? '';
    final detailUrl = room.detailUrl?.trim() ?? '';
    final statusTone = status.isEmpty
        ? ThudoStatusTone.info
        : _campusStatusTone(status);

    return ThudoSurface(
      onTap: detailUrl.isEmpty
          ? null
          : () => unawaited(
              openAuthenticatedWebView(
                context,
                title: name,
                url: detailUrl,
                subtitle: 'INFO 会议室详情',
              ),
            ),
      leadingAccentColor: switch (statusTone) {
        ThudoStatusTone.success => colors.tokens.success,
        ThudoStatusTone.danger => colors.tokens.danger,
        ThudoStatusTone.warning => colors.tokens.warning,
        _ => colors.tokens.info,
      },
      padding: const EdgeInsets.fromLTRB(16, 13, 16, 13),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Text(
                  name,
                  style: textTheme.titleSmall?.copyWith(
                    fontWeight: FontWeight.w700,
                    color: colors.ink,
                  ),
                ),
              ),
              if (status.isNotEmpty) ...[
                const SizedBox(width: 8),
                ThudoStatusPill(
                  label: status,
                  tone: statusTone,
                  compact: true,
                ),
              ],
            ],
          ),
          const SizedBox(height: 6),
          Wrap(
            spacing: 12,
            runSpacing: 6,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              if (location.isNotEmpty)
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      Icons.place_outlined,
                      size: 14,
                      color: colors.muted,
                    ),
                    const SizedBox(width: 4),
                    Text(
                      location,
                      style: textTheme.bodySmall?.copyWith(color: colors.muted),
                    ),
                  ],
                ),
              if (room.capacity != null && room.capacity! > 0)
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      Icons.groups_outlined,
                      size: 14,
                      color: colors.muted,
                    ),
                    const SizedBox(width: 4),
                    Text(
                      '容量 ${room.capacity} 人',
                      style: textTheme.bodySmall?.copyWith(
                        color: colors.muted,
                        fontFeatures: const [FontFeature.tabularFigures()],
                      ),
                    ),
                  ],
                ),
              if (department.isNotEmpty)
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      Icons.apartment_outlined,
                      size: 14,
                      color: colors.muted,
                    ),
                    const SizedBox(width: 4),
                    Text(
                      department,
                      style: textTheme.bodySmall?.copyWith(color: colors.muted),
                    ),
                  ],
                ),
            ],
          ),
          if (room.equipment.isNotEmpty) ...[
            const SizedBox(height: 6),
            Wrap(
              spacing: 6,
              runSpacing: 4,
              children: [
                for (final eq in room.equipment)
                  if (eq.trim().isNotEmpty)
                    ThudoStatusPill(
                      label: eq.trim(),
                      tone: ThudoStatusTone.neutral,
                      compact: true,
                    ),
              ],
            ),
          ],
          if (contact.isNotEmpty || remark.isNotEmpty) ...[
            const SizedBox(height: 6),
            Text(
              [
                if (contact.isNotEmpty) '联系：$contact',
                if (remark.isNotEmpty) remark,
              ].join(' · '),
              style: textTheme.bodySmall?.copyWith(color: colors.muted),
            ),
          ],
        ],
      ),
    );
  }
}

class _ClassroomApplicationCard extends StatelessWidget {
  const _ClassroomApplicationCard({required this.application});

  final Map<String, dynamic> application;

  @override
  Widget build(BuildContext context) {
    final colors = ThudoColors.of(context);
    final textTheme = Theme.of(context).textTheme;
    final classroom = _asTrimmedText(application['classroom']);
    final building = _asTrimmedText(application['building']);
    final date = _asTrimmedText(application['date']);
    final timeSlot = _asTrimmedText(application['time_slot']);
    final purpose = _asTrimmedText(application['purpose']);
    final applicant = _asTrimmedText(application['applicant']);
    final status = _asTrimmedText(application['status']);
    final appliedAt = _asTrimmedText(application['applied_at']);
    final remarks = _asTrimmedText(application['remarks']);
    final title = [
      if (building.isNotEmpty) building,
      if (classroom.isNotEmpty) classroom,
    ].join(' · ');
    final timeLine = [
      if (date.isNotEmpty) date,
      if (timeSlot.isNotEmpty) timeSlot,
    ].join(' ');
    final statusTone = _campusStatusTone(status);

    return ThudoSurface(
      leadingAccentColor: switch (statusTone) {
        ThudoStatusTone.success => colors.tokens.success,
        ThudoStatusTone.danger => colors.tokens.danger,
        ThudoStatusTone.warning => colors.tokens.warning,
        _ => colors.primary,
      },
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Text(
                  title.isEmpty ? '教室借用申请' : title,
                  style: textTheme.titleSmall?.copyWith(
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
              if (status.isNotEmpty) ...[
                const SizedBox(width: 8),
                ThudoStatusPill(
                  label: status,
                  tone: statusTone,
                  compact: true,
                ),
              ],
            ],
          ),
          if (timeLine.isNotEmpty) ...[
            const SizedBox(height: 6),
            Text(
              '使用时间：$timeLine',
              style: textTheme.bodySmall?.copyWith(
                color: colors.muted,
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
            ),
          ],
          if (purpose.isNotEmpty) ...[
            const SizedBox(height: 4),
            Text('申请用途：$purpose', style: textTheme.bodySmall),
          ],
          if (applicant.isNotEmpty || appliedAt.isNotEmpty) ...[
            const SizedBox(height: 4),
            Text(
              [
                if (applicant.isNotEmpty) '申请人：$applicant',
                if (appliedAt.isNotEmpty) '提交时间：$appliedAt',
              ].join(' · '),
              style: textTheme.bodySmall?.copyWith(color: colors.muted),
            ),
          ],
          if (remarks.isNotEmpty) ...[
            const SizedBox(height: 4),
            Text(
              '备注：$remarks',
              style: textTheme.bodySmall?.copyWith(color: colors.muted),
            ),
          ],
        ],
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// Tab 5: 历史评教记录
// ---------------------------------------------------------------------------

class _HistoryEvaluationsTab extends ConsumerWidget {
  const _HistoryEvaluationsTab();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final evalAsync = ref.watch(assessmentHistoryEvaluationsProvider);
    final textTheme = Theme.of(context).textTheme;
    final rawItems = evalAsync.value?['items'];
    final items = rawItems is List
        ? rawItems.whereType<Map<String, dynamic>>().toList(growable: false)
        : const <Map<String, dynamic>>[];

    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 1440),
        child: RefreshIndicator(
          onRefresh: () async {
            ref.invalidate(assessmentHistoryEvaluationsProvider);
            try {
              await ref.read(assessmentHistoryEvaluationsProvider.future);
            } on Object {
              // Error state is rendered by the provider watcher.
            }
          },
          child: ListView(
            key: const ValueKey('campus-life-history-evaluations-list'),
            physics: const AlwaysScrollableScrollPhysics(),
            padding: const EdgeInsets.fromLTRB(20, 18, 20, 32),
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text('历史评教记录', style: textTheme.titleMedium),
                  ),
                  if (evalAsync.hasValue)
                    ThudoStatusPill(
                      icon: Icons.rate_review_outlined,
                      label: '共 ${items.length} 条',
                      tone: ThudoStatusTone.primary,
                      compact: true,
                    ),
                ],
              ),
              const SizedBox(height: 6),
              ThudoFixedProgressSlot(
                active: evalAsync.isLoading && evalAsync.hasValue,
                borderRadius: BorderRadius.circular(999),
              ),
              const SizedBox(height: 4),
              evalAsync.when(
                skipLoadingOnRefresh: true,
                skipLoadingOnReload: true,
                loading: () => const ThudoListSkeleton(itemCount: 4),
                error: (error, _) => _ErrorCard(
                  message: campusLifeExtraErrorMessage(error),
                  onRetry: () =>
                      ref.invalidate(assessmentHistoryEvaluationsProvider),
                ),
                data: (_) {
                  if (items.isEmpty) {
                    return const _StatusCard(
                      icon: Icons.rate_review_outlined,
                      title: '暂无历史评教记录',
                      subtitle: '下拉可刷新已完成评教列表。',
                    );
                  }
                  return Column(
                    children: [
                      for (final item in items) ...[
                        _HistoryEvaluationCard(item: item),
                        const SizedBox(height: 10),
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

class _HistoryEvaluationCard extends StatelessWidget {
  const _HistoryEvaluationCard({required this.item});

  final Map<String, dynamic> item;

  @override
  Widget build(BuildContext context) {
    final colors = ThudoColors.of(context);
    final textTheme = Theme.of(context).textTheme;
    final courseName = _asTrimmedText(item['course_name']);
    final semester = _asTrimmedText(item['semester']);
    final courseCode = _asTrimmedText(item['course_code']);
    final courseSeq = _asTrimmedText(item['course_sequence']);
    final teacher = _asTrimmedText(item['teacher']);
    final evalType = _asTrimmedText(item['evaluation_type']);
    final status = _asTrimmedText(item['status']);
    final evaluatedAt = _asTrimmedText(item['evaluated_at']);
    final score = _asTrimmedText(item['score']);
    final codeLabel = [
      if (courseCode.isNotEmpty) courseCode,
      if (courseSeq.isNotEmpty) courseSeq,
    ].join('-');
    final metaParts = <String>[
      if (semester.isNotEmpty) semester,
      if (codeLabel.isNotEmpty) codeLabel,
      if (teacher.isNotEmpty) '教师：$teacher',
      if (evalType.isNotEmpty) evalType,
    ];
    final statusTone = _campusStatusTone(status);

    return ThudoSurface(
      leadingAccentColor: switch (statusTone) {
        ThudoStatusTone.success => colors.tokens.success,
        ThudoStatusTone.danger => colors.tokens.danger,
        ThudoStatusTone.warning => colors.tokens.warning,
        _ => colors.primary,
      },
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Text(
                  courseName.isEmpty ? '未知课程' : courseName,
                  style: textTheme.titleSmall?.copyWith(
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
              if (score.isNotEmpty) ...[
                const SizedBox(width: 8),
                ThudoStatusPill(
                  label: '评分 $score',
                  tone: ThudoStatusTone.primary,
                  compact: true,
                ),
              ],
              if (status.isNotEmpty) ...[
                const SizedBox(width: 8),
                ThudoStatusPill(
                  label: status,
                  tone: statusTone,
                  compact: true,
                ),
              ],
            ],
          ),
          if (metaParts.isNotEmpty) ...[
            const SizedBox(height: 6),
            Text(
              metaParts.join(' · '),
              style: textTheme.bodySmall?.copyWith(color: colors.muted),
            ),
          ],
          if (evaluatedAt.isNotEmpty) ...[
            const SizedBox(height: 4),
            Text(
              '评教时间：$evaluatedAt',
              style: textTheme.bodySmall?.copyWith(
                color: colors.muted,
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
            ),
          ],
        ],
      ),
    );
  }
}

String _asTrimmedText(Object? value) {
  if (value == null) return '';
  return value.toString().trim();
}

ThudoStatusTone _campusStatusTone(String status) {
  if (status.contains('通过') ||
      status.contains('完成') ||
      status.contains('已评') ||
      status.contains('批准') ||
      status.contains('成功')) {
    return ThudoStatusTone.success;
  }
  if (status.contains('驳回') ||
      status.contains('拒绝') ||
      status.contains('失败') ||
      status.contains('取消') ||
      status.contains('未通过')) {
    return ThudoStatusTone.danger;
  }
  if (status.contains('审核') ||
      status.contains('待') ||
      status.contains('处理中')) {
    return ThudoStatusTone.warning;
  }
  return ThudoStatusTone.neutral;
}
