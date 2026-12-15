import 'dart:async';
import 'dart:io';

import 'package:file_selector/file_selector.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:forui/forui.dart';
import 'package:material_ui/material_ui.dart';
import 'package:thukit/info_portal.dart' as info_sdk;
import 'package:thukit/news.dart' as sdk;
import 'package:thukit/read.dart' as provenance;

import '../../core/core.dart';
import '../../data/thukit_failure.dart';
import '../../state/thukit_client_provider.dart';
import '../../state/thukit_info_portal_controller.dart';
import '../../state/thukit_news_controller.dart';
import '../overview/widgets/overview_components.dart' as overview;
import '../services/widgets/service_feature_frame.dart';

/// Best-effort loader for today's office notices (`今日办公通知`).
/// Silently degrades to an empty list on error so it never blocks the main feed.
final _infoTodayOfficeNoticesProvider =
    FutureProvider.autoDispose<List<info_sdk.InfoNewsTodayOfficeNotice>>((
      ref,
    ) async {
      try {
        final client = await ref.watch(thuKitClientProvider.future);
        return await ThuKitFailure.guard(
          () => client.infoPortal.todayOfficeNotices(),
        );
      } on Object {
        return const <info_sdk.InfoNewsTodayOfficeNotice>[];
      }
    }, retry: (_, _) => null);

enum _NewsTab { feed, recent, favorites, subscriptions }

/// INFO news list, favorites, subscriptions, and article detail page backed by
/// `package:thukit/news.dart` and `package:thukit/info_portal.dart`.
class ThuKitNewsPage extends ConsumerStatefulWidget {
  const ThuKitNewsPage({
    super.key,
    this.savePathPicker,
    this.articleIdResolver,
    this.attachmentFileIdResolver,
    this.externalUrlResolver,
    this.enrichedDetailLoader,
  });

  /// Override only for deterministic widget tests; production uses `file_selector`.
  final Future<String?> Function(String suggestedName)? savePathPicker;

  /// Optional resolver mapping an article to its INFO `xxid` for like toggles.
  final String? Function(sdk.NewsArticle article, sdk.NewsArticleDetail detail)?
  articleIdResolver;

  /// Optional resolver mapping an attachment to its INFO `fileId` for downloads.
  final String? Function(
    sdk.NewsAttachment attachment,
    int index,
    sdk.NewsArticleDetail detail,
  )?
  attachmentFileIdResolver;

  /// Optional resolver returning an external/PDF URL (`zxurl`) for an article.
  final String? Function(sdk.NewsArticle article)? externalUrlResolver;

  /// Optional loader returning an enriched [info_sdk.InfoNewsDetail] for an
  /// article `xxid` when available.
  final Future<info_sdk.InfoNewsDetail?> Function(String xxid)?
  enrichedDetailLoader;

  @override
  ConsumerState<ThuKitNewsPage> createState() => _ThuKitNewsPageState();
}

class _ThuKitNewsPageState extends ConsumerState<ThuKitNewsPage> {
  _NewsTab _tab = _NewsTab.feed;
  static const String _selectedChannelLmid = 'all';
  String? _selectedDepartmentFilter;
  String? _selectedSubcategoryFilter;
  String _recentOType = 'all';
  final Set<int> _busyFavoriteHashes = <int>{};
  final Set<int> _busySubscriptionHashes = <int>{};
  final Map<String, Map<String, dynamic>> _newsMediaById =
      <String, Map<String, dynamic>>{};
  final Set<String> _requestedNewsMediaIds = <String>{};

  void _schedulePrefetchNewsMedia(Iterable<String> rawIds) {
    final missing = rawIds
        .map((id) => id.trim())
        .where((id) => id.isNotEmpty && !_requestedNewsMediaIds.contains(id))
        .toSet()
        .toList(growable: false);
    if (missing.isEmpty) return;
    _requestedNewsMediaIds.addAll(missing);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      unawaited(_prefetchNewsMedia(missing));
    });
  }

  Future<void> _prefetchNewsMedia(List<String> xxids) async {
    try {
      final gateway = await ref.read(thuKitInfoPortalProvider.future);
      final rows = await gateway.newsMedia(xxids);
      if (!mounted || rows.isEmpty) return;
      final updates = <String, Map<String, dynamic>>{};
      for (var i = 0; i < rows.length; i++) {
        final row = rows[i];
        final key = _pickMapText(row, const ['xxid', 'id', 'newsId', 'articleId']);
        final resolvedKey = key.isNotEmpty
            ? key
            : (i < xxids.length ? xxids[i] : '');
        if (resolvedKey.isNotEmpty) {
          updates[resolvedKey] = row;
        }
      }
      if (updates.isNotEmpty) {
        setState(() => _newsMediaById.addAll(updates));
      }
    } on Object {
      // Media previews are best-effort and never block the news list.
    }
  }

  Future<void> _refreshCurrent() async {
    switch (_tab) {
      case _NewsTab.feed:
        ref.invalidate(infoNewsBannerProvider(_selectedChannelLmid));
        ref.invalidate(infoNewsDepartmentsProvider(_selectedChannelLmid));
        ref.invalidate(infoNewsSubcategoriesProvider(_selectedChannelLmid));
        ref.invalidate(_infoTodayOfficeNoticesProvider);
        await ref.read(thuKitNewsFeedProvider.notifier).refresh();
      case _NewsTab.recent:
        _requestedNewsMediaIds.clear();
        _newsMediaById.clear();
        final args = (oType: _recentOType, page: 1, pageSize: 20);
        ref.invalidate(infoRecentNewsProvider(args));
        await ref.read(infoRecentNewsProvider(args).future);
      case _NewsTab.favorites:
        ref.invalidate(thuKitNewsFavoritesProvider);
        await ref.read(thuKitNewsFavoritesProvider.future);
      case _NewsTab.subscriptions:
        ref.invalidate(thuKitNewsSubscriptionsProvider);
        await ref.read(thuKitNewsSubscriptionsProvider.future);
    }
  }

  Future<bool?> _toggleFavorite(sdk.NewsArticle article) async {
    final hash = identityHashCode(article.reference);
    if (_busyFavoriteHashes.contains(hash)) return null;
    setState(() => _busyFavoriteHashes.add(hash));
    try {
      final actions = await ref.read(thuKitNewsActionsProvider.future);
      if (article.favorited) {
        await actions.removeFavorite(article.reference);
      } else {
        await actions.addFavorite(article.reference);
      }
      if (!mounted) return null;
      final next = !article.favorited;
      showThudoToast(context, next ? '已收藏公告' : '已取消收藏');
      ref.invalidate(thuKitNewsFavoritesProvider);
      unawaited(ref.read(thuKitNewsFeedProvider.notifier).refresh());
      return next;
    } on Object catch (error) {
      if (mounted) {
        showThudoToast(context, newsFailureMessage(error), isError: true);
      }
      return null;
    } finally {
      if (mounted) {
        setState(() => _busyFavoriteHashes.remove(hash));
      }
    }
  }

  Future<void> _openAddSubscriptionDialog() async {
    sdk.NewsCatalog catalogData;
    try {
      catalogData = (await ref.read(thuKitNewsCatalogProvider.future)).data;
    } on Object catch (error) {
      if (mounted) {
        showThudoToast(context, newsFailureMessage(error), isError: true);
      }
      catalogData = sdk.NewsCatalog(
        sources: const [],
        channels: const [],
        channelCoverage: sdk.NewsCatalogCoverage.unknown,
      );
    }
    if (!mounted) return;
    final draft = await showThudoDialog<
      ({
        sdk.NewsChannel? channel,
        sdk.NewsSource? source,
        String keyword,
      })
    >(
      context: context,
      builder: (_) => _AddSubscriptionDialog(catalog: catalogData),
    );
    if (draft == null || !mounted) return;
    try {
      final actions = await ref.read(thuKitNewsActionsProvider.future);
      await actions.addSubscription(
        channel: draft.channel?.reference,
        source: draft.source?.reference,
        keyword: draft.keyword.trim().isEmpty ? null : draft.keyword.trim(),
      );
      if (!mounted) return;
      showThudoToast(context, '已添加订阅规则');
      ref.invalidate(thuKitNewsSubscriptionsProvider);
    } on Object catch (error) {
      if (mounted) {
        showThudoToast(context, newsFailureMessage(error), isError: true);
      }
    }
  }

  Future<void> _removeSubscription(sdk.NewsSubscription rule) async {
    final hash = identityHashCode(rule.reference);
    if (_busySubscriptionHashes.contains(hash)) return;
    setState(() => _busySubscriptionHashes.add(hash));
    try {
      final actions = await ref.read(thuKitNewsActionsProvider.future);
      await actions.removeSubscription(rule.reference);
      if (!mounted) return;
      showThudoToast(context, '已取消订阅「${rule.title}」');
      ref.invalidate(thuKitNewsSubscriptionsProvider);
    } on Object catch (error) {
      if (mounted) {
        showThudoToast(context, newsFailureMessage(error), isError: true);
      }
    } finally {
      if (mounted) {
        setState(() => _busySubscriptionHashes.remove(hash));
      }
    }
  }

  Future<void> _openArticleDetail(sdk.NewsArticle article) async {
    await showThudoDialog<void>(
      context: context,
      builder: (_) => ThuKitNewsDetailDialog(
        article: article,
        savePathPicker: widget.savePathPicker,
        articleIdResolver: widget.articleIdResolver,
        attachmentFileIdResolver: widget.attachmentFileIdResolver,
        enrichedDetailLoader: widget.enrichedDetailLoader,
        onToggleFavorite: () => _toggleFavorite(article),
      ),
    );
  }

  Future<void> _openTodayOfficeNoticesDialog(
    List<info_sdk.InfoNewsTodayOfficeNotice> notices,
  ) async {
    await showThudoDialog<void>(
      context: context,
      builder: (_) => _TodayOfficeNoticesDialog(notices: notices),
    );
  }

  @override
  Widget build(BuildContext context) {
    final todayNotices =
        ref.watch(_infoTodayOfficeNoticesProvider).asData?.value ??
        const <info_sdk.InfoNewsTodayOfficeNotice>[];
    final scheme = Theme.of(context).colorScheme;
    return ThudoPageScaffold(
      title: const Text('信息门户 · 通知公告'),
      actions: [
        if (_tab == _NewsTab.subscriptions)
          _foruiButton(
            context,
            key: const ValueKey('news-subscription-add-button'),
            variant: FButtonVariant.secondary,
            onPress: _openAddSubscriptionDialog,
            prefix: const Icon(Icons.add, size: 16),
            child: const Text('添加订阅'),
          ),
        ThudoIconButton(
          tooltip: '刷新',
          onPressed: () => unawaited(_refreshCurrent()),
          icon: const Icon(Icons.refresh),
        ),
      ],
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 1440),
          child: Padding(
            padding: const EdgeInsets.all(20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    ThudoFilterPill(
                      key: const ValueKey('news-tab-feed'),
                      label: '全部通知',
                      selected: _tab == _NewsTab.feed,
                      expand: false,
                      onPressed: () => setState(() => _tab = _NewsTab.feed),
                    ),
                    ThudoFilterPill(
                      key: const ValueKey('news-tab-recent'),
                      label: '最新动态',
                      selected: _tab == _NewsTab.recent,
                      expand: false,
                      onPressed: () => setState(() => _tab = _NewsTab.recent),
                    ),
                    ThudoFilterPill(
                      key: const ValueKey('news-tab-favorites'),
                      label: '我的收藏',
                      selected: _tab == _NewsTab.favorites,
                      expand: false,
                      onPressed: () =>
                          setState(() => _tab = _NewsTab.favorites),
                    ),
                    ThudoFilterPill(
                      key: const ValueKey('news-tab-subscriptions'),
                      label: '我的订阅',
                      selected: _tab == _NewsTab.subscriptions,
                      expand: false,
                      onPressed: () =>
                          setState(() => _tab = _NewsTab.subscriptions),
                    ),
                    if (todayNotices.isNotEmpty)
                      _foruiButton(
                        context,
                        key: const ValueKey('news-today-office-notices-entry'),
                        variant: FButtonVariant.secondary,
                        onPress: () => unawaited(
                          _openTodayOfficeNoticesDialog(todayNotices),
                        ),
                        prefix: Icon(
                          Icons.campaign_outlined,
                          size: 15,
                          color: scheme.primary,
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const Text('今日办公通知'),
                            const SizedBox(width: 6),
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 6,
                                vertical: 1,
                              ),
                              decoration: BoxDecoration(
                                color: scheme.primary.withValues(alpha: 0.14),
                                borderRadius: BorderRadius.circular(999),
                              ),
                              child: Text(
                                '${todayNotices.length}',
                                style: Theme.of(context).textTheme.labelSmall
                                    ?.copyWith(
                                      color: scheme.primary,
                                      fontWeight: FontWeight.w700,
                                      fontFeatures: const [
                                        FontFeature.tabularFigures(),
                                      ],
                                    ),
                              ),
                            ),
                          ],
                        ),
                      ),
                  ],
                ),
                const SizedBox(height: 14),
                Expanded(
                  child: IndexedStack(
                    index: _tab.index,
                    children: [
                      _buildFeedTab(),
                      _buildRecentTab(),
                      _buildFavoritesTab(),
                      _buildSubscriptionsTab(),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildFeedTab() {
    final asyncFeed = ref.watch(thuKitNewsFeedProvider);
    final banners =
        ref.watch(infoNewsBannerProvider(_selectedChannelLmid)).asData?.value ??
        const <Map<String, dynamic>>[];
    final departments =
        ref
            .watch(infoNewsDepartmentsProvider(_selectedChannelLmid))
            .asData
            ?.value ??
        const <Map<String, dynamic>>[];
    final subcategories =
        ref
            .watch(infoNewsSubcategoriesProvider(_selectedChannelLmid))
            .asData
            ?.value ??
        const <Map<String, dynamic>>[];

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        ThudoFixedProgressSlot(
          active: asyncFeed.isLoading && asyncFeed.hasValue,
        ),
        Expanded(
          child: RefreshIndicator(
            onRefresh: () => ref.read(thuKitNewsFeedProvider.notifier).refresh(),
            child: asyncFeed.when(
              skipLoadingOnRefresh: true,
              skipLoadingOnReload: true,
              loading: () => const SingleChildScrollView(
                physics: AlwaysScrollableScrollPhysics(),
                child: ThudoNewsFeedSkeleton(showBanner: true),
              ),
              error: (error, _) => _ErrorRetry(
                message: newsFailureMessage(error),
                onRetry: () =>
                    ref.read(thuKitNewsFeedProvider.notifier).refresh(),
              ),
              data: (result) {
        final allArticles = result.data.articles;
        final filtered = allArticles.where((article) {
          if (_selectedDepartmentFilter != null &&
              _selectedDepartmentFilter!.isNotEmpty) {
            final srcText = article.source.trim();
            if (!srcText.contains(_selectedDepartmentFilter!)) return false;
          }
          if (_selectedSubcategoryFilter != null &&
              _selectedSubcategoryFilter!.isNotEmpty) {
            final chText = article.channel.trim();
            if (!chText.contains(_selectedSubcategoryFilter!)) return false;
          }
          return true;
        }).toList(growable: false);

        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (banners.isNotEmpty) ...[
              SizedBox(
                key: const ValueKey('news-banner-strip'),
                height: 76,
                child: ListView.separated(
                  scrollDirection: Axis.horizontal,
                  itemCount: banners.length,
                  separatorBuilder: (_, _) => const SizedBox(width: 10),
                  itemBuilder: (context, index) {
                    final item = banners[index];
                    final parsedBanner = parseNewsBannerItemJson(item);
                    final title = parsedBanner.title;
                    final subtitle = parsedBanner.subtitle;
                    final bannerExternalUrl = parsedBanner.linkUrl;
                    final bannerImageUrl = parsedBanner.imageUrl;
                    final scheme = Theme.of(context).colorScheme;
                    return ConstrainedBox(
                      constraints: const BoxConstraints(
                        minWidth: 220,
                        maxWidth: 320,
                      ),
                      child: overview.ThudoSurface(
                        tone: overview.ThudoSurfaceTone.subtle,
                        leadingAccentColor: scheme.primary,
                        onTap: bannerExternalUrl.isEmpty
                            ? null
                            : () => unawaited(
                                _openNewsExternalUrl(
                                  context,
                                  title: title.isEmpty ? '门户横幅公告' : title,
                                  url: bannerExternalUrl,
                                ),
                              ),
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 10,
                        ),
                        child: Row(
                          children: [
                            if (bannerImageUrl.isNotEmpty) ...[
                              ClipRRect(
                                borderRadius: BorderRadius.circular(6),
                                child: Image.network(
                                  bannerImageUrl,
                                  width: 48,
                                  height: 48,
                                  fit: BoxFit.cover,
                                  errorBuilder: (_, _, _) =>
                                      const SizedBox.shrink(),
                                ),
                              ),
                              const SizedBox(width: 10),
                            ],
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                mainAxisAlignment: MainAxisAlignment.center,
                                children: [
                                  Text(
                                    title.isEmpty ? '门户横幅公告' : title,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: Theme.of(context)
                                        .textTheme
                                        .titleSmall
                                        ?.copyWith(fontWeight: FontWeight.w600),
                                  ),
                                  if (subtitle.isNotEmpty) ...[
                                    const SizedBox(height: 2),
                                    Text(
                                      subtitle,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: Theme.of(context)
                                          .textTheme
                                          .bodySmall
                                          ?.copyWith(
                                            color: scheme.onSurfaceVariant,
                                          ),
                                    ),
                                  ],
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                    );
                  },
                ),
              ),
              const SizedBox(height: 10),
            ],
            if (departments.isNotEmpty) ...[
              Row(
                key: const ValueKey('news-dept-filters'),
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  Text(
                    '单位',
                    style: Theme.of(context).textTheme.labelMedium?.copyWith(
                      color: Theme.of(context).colorScheme.onSurfaceVariant,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: SingleChildScrollView(
                      scrollDirection: Axis.horizontal,
                      child: Row(
                        children: [
                          ThudoFilterPill(
                            label: '全部单位',
                            selected: _selectedDepartmentFilter == null,
                            expand: false,
                            onPressed: () =>
                                setState(() => _selectedDepartmentFilter = null),
                          ),
                          for (final dept in departments.take(20))
                            if (_pickMapText(dept, const [
                              'dwmc',
                              'name',
                              'mc',
                              'label',
                            ]).isNotEmpty) ...[
                              const SizedBox(width: 6),
                              Builder(
                                builder: (context) {
                                  final label = _pickMapText(dept, const [
                                    'dwmc',
                                    'name',
                                    'mc',
                                    'label',
                                  ]);
                                  return ThudoFilterPill(
                                    label: label,
                                    selected: _selectedDepartmentFilter == label,
                                    expand: false,
                                    onPressed: () => setState(() {
                                      _selectedDepartmentFilter =
                                          _selectedDepartmentFilter == label
                                          ? null
                                          : label;
                                    }),
                                  );
                                },
                              ),
                            ],
                        ],
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 6),
            ],
            if (subcategories.isNotEmpty) ...[
              Row(
                key: const ValueKey('news-subcat-filters'),
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  Text(
                    '分类',
                    style: Theme.of(context).textTheme.labelMedium?.copyWith(
                      color: Theme.of(context).colorScheme.onSurfaceVariant,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: SingleChildScrollView(
                      scrollDirection: Axis.horizontal,
                      child: Row(
                        children: [
                          ThudoFilterPill(
                            label: '全部分类',
                            selected: _selectedSubcategoryFilter == null,
                            expand: false,
                            onPressed: () =>
                                setState(() => _selectedSubcategoryFilter = null),
                          ),
                          for (final sub in subcategories.take(20))
                            if (_pickMapText(sub, const [
                              'lmmc',
                              'name',
                              'mc',
                              'label',
                            ]).isNotEmpty) ...[
                              const SizedBox(width: 6),
                              Builder(
                                builder: (context) {
                                  final label = _pickMapText(sub, const [
                                    'lmmc',
                                    'name',
                                    'mc',
                                    'label',
                                  ]);
                                  return ThudoFilterPill(
                                    label: label,
                                    selected: _selectedSubcategoryFilter == label,
                                    expand: false,
                                    onPressed: () => setState(() {
                                      _selectedSubcategoryFilter =
                                          _selectedSubcategoryFilter == label
                                          ? null
                                          : label;
                                    }),
                                  );
                                },
                              ),
                            ],
                        ],
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 6),
            ],
            Expanded(
              child: filtered.isEmpty
                  ? ListView(
                      physics: const AlwaysScrollableScrollPhysics(),
                      children: const [
                        SizedBox(height: 60),
                        Center(
                          child: ThudoEmptyStateCard(
                            icon: Icons.campaign_outlined,
                            title: '暂无通知公告',
                            subtitle: '当前筛选条件下没有可展示的信息门户公告，可清除筛选或刷新重试。',
                            compact: true,
                          ),
                        ),
                      ],
                    )
                  : ListView.separated(
                        physics: const AlwaysScrollableScrollPhysics(),
                        itemCount: filtered.length,
                        separatorBuilder: (_, _) => const SizedBox(height: 8),
                        itemBuilder: (context, index) =>
                            _buildArticleCard(filtered[index], index),
                      ),
            ),
          ],
        );
      },
    ),
          ),
        ),
      ],
    );
  }

  Widget _buildRecentTab() {
    final args = (oType: _recentOType, page: 1, pageSize: 20);
    final asyncRecent = ref.watch(infoRecentNewsProvider(args));
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Wrap(
          spacing: 6,
          runSpacing: 6,
          children: [
            ThudoFilterPill(
              label: '全部动态',
              selected: _recentOType == 'all',
              expand: false,
              onPressed: () => setState(() => _recentOType = 'all'),
            ),
            ThudoFilterPill(
              label: '通知公告',
              selected: _recentOType == 'notice',
              expand: false,
              onPressed: () => setState(() => _recentOType = 'notice'),
            ),
            ThudoFilterPill(
              label: '新闻资讯',
              selected: _recentOType == 'news',
              expand: false,
              onPressed: () => setState(() => _recentOType = 'news'),
            ),
          ],
        ),
        const SizedBox(height: 10),
        ThudoFixedProgressSlot(
          active: asyncRecent.isLoading && asyncRecent.hasValue,
        ),
        Expanded(
          child: RefreshIndicator(
            onRefresh: () async {
              ref.invalidate(infoRecentNewsProvider(args));
              await ref.read(infoRecentNewsProvider(args).future).catchError((_) => const <String, dynamic>{});
            },
            child: asyncRecent.when(
              skipLoadingOnRefresh: true,
              skipLoadingOnReload: true,
              loading: () => const SingleChildScrollView(
                physics: AlwaysScrollableScrollPhysics(),
                child: ThudoNewsFeedSkeleton(showBanner: false),
              ),
              error: (error, _) => _ErrorRetry(
                message: infoPortalFailureMessage(error),
                onRetry: () => ref.invalidate(infoRecentNewsProvider(args)),
              ),
              data: (payload) {
                final items = _extractRecentNewsItems(payload);
                if (items.isEmpty) {
                  return ListView(
                    physics: const AlwaysScrollableScrollPhysics(),
                    children: const [
                      SizedBox(height: 60),
                      Center(
                        child: ThudoEmptyStateCard(
                          icon: Icons.bolt_outlined,
                          title: '暂无最新动态',
                          subtitle: '当前分类下没有最新门户动态。',
                          compact: true,
                        ),
                      ),
                    ],
                  );
                }
                _schedulePrefetchNewsMedia(
                  items.map(
                    (item) => _pickMapText(item, const ['xxid', 'id', 'newsId']),
                  ),
                );
                return ListView.separated(
                    physics: const AlwaysScrollableScrollPhysics(),
                    key: const ValueKey('news-recent-list'),
                    itemCount: items.length,
                    separatorBuilder: (_, _) => const SizedBox(height: 8),
                    itemBuilder: (context, index) {
                      final item = items[index];
                      final xxid = _pickMapText(item, const ['xxid', 'id', 'newsId']);
                      final media = xxid.isEmpty ? null : _newsMediaById[xxid];
                      final mediaInfo = _extractInfoMediaPreview(media);
                      final parsedRecent = parseRecentNewsItemJson(item);
                      final title = parsedRecent.title;
                      final dept = parsedRecent.department;
                      final time = parsedRecent.publishedAt;
                      final channel = parsedRecent.channel;
                      final externalUrl = parsedRecent.externalUrl;
                      final isPdf =
                          externalUrl.isNotEmpty && _isPdfUrl(externalUrl);
                      final scheme = Theme.of(context).colorScheme;
                      return overview.ThudoSurface(
                        tone: overview.ThudoSurfaceTone.raised,
                        padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
                        onTap: externalUrl.isEmpty
                            ? null
                            : () => unawaited(
                                _openNewsExternalUrl(
                                  context,
                                  title: title.isEmpty ? '最新动态' : title,
                                  url: externalUrl,
                                ),
                              ),
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.center,
                          children: [
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    title.isEmpty ? '未命名动态' : title,
                                    style: Theme.of(context).textTheme.titleSmall
                                        ?.copyWith(fontWeight: FontWeight.w600),
                                  ),
                                  const SizedBox(height: 6),
                                  Wrap(
                                    spacing: 8,
                                    runSpacing: 4,
                                    crossAxisAlignment: WrapCrossAlignment.center,
                                    children: [
                                      if (channel.isNotEmpty)
                                        ThudoStatusPill(
                                          label: channel,
                                          tone: ThudoStatusTone.primary,
                                          compact: true,
                                        ),
                                      if (dept.isNotEmpty)
                                        ThudoStatusPill(
                                          icon: Icons.apartment_rounded,
                                          label: dept,
                                          tone: ThudoStatusTone.neutral,
                                          compact: true,
                                        ),
                                      if (externalUrl.isNotEmpty)
                                        ThudoStatusPill(
                                          key: ValueKey(
                                            'news-recent-external-pill-$index',
                                          ),
                                          icon: isPdf
                                              ? Icons.picture_as_pdf_outlined
                                              : Icons.open_in_new_rounded,
                                          label: isPdf ? 'PDF 简报' : '外链',
                                          tone: isPdf
                                              ? ThudoStatusTone.warning
                                              : ThudoStatusTone.info,
                                          compact: true,
                                        ),
                                      if (mediaInfo != null &&
                                          mediaInfo.imageUrl.isEmpty)
                                        ThudoStatusPill(
                                          key: ValueKey('news-media-pill-$xxid'),
                                          icon: mediaInfo.isVideo
                                              ? Icons.play_circle_outline_rounded
                                              : Icons.image_outlined,
                                          label: mediaInfo.badgeLabel,
                                          tone: ThudoStatusTone.info,
                                          compact: true,
                                        ),
                                      if (time.isNotEmpty)
                                        Text(
                                          time,
                                          style: Theme.of(context)
                                              .textTheme
                                              .labelSmall
                                              ?.copyWith(
                                                color: scheme.onSurfaceVariant,
                                              ),
                                        ),
                                    ],
                                  ),
                                ],
                              ),
                            ),
                            if (mediaInfo != null &&
                                mediaInfo.imageUrl.isNotEmpty) ...[
                              const SizedBox(width: 10),
                              _InfoMediaThumbnail(
                                key: ValueKey('news-media-thumb-$xxid'),
                                imageUrl: mediaInfo.imageUrl,
                                isVideo: mediaInfo.isVideo,
                                badgeLabel: mediaInfo.badgeLabel,
                              ),
                            ],
                            if (externalUrl.isNotEmpty) ...[
                              const SizedBox(width: 6),
                              ThudoIconButton(
                                key: ValueKey(
                                  'news-recent-external-open-$index',
                                ),
                                tooltip: isPdf ? '打开 PDF 简报' : '在 WebView 中打开外链',
                                onPressed: () => unawaited(
                                  _openNewsExternalUrl(
                                    context,
                                    title: title.isEmpty ? '最新动态' : title,
                                    url: externalUrl,
                                  ),
                                ),
                                icon: Icon(
                                  isPdf
                                      ? Icons.picture_as_pdf_outlined
                                      : Icons.open_in_new_rounded,
                                  size: 18,
                                  color: scheme.primary,
                                ),
                              ),
                            ],
                          ],
                        ),
                      );
                    },
                  );
              },
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildFavoritesTab() {
    final asyncFavs = ref.watch(thuKitNewsFavoritesProvider);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        ThudoFixedProgressSlot(
          active: asyncFavs.isLoading && asyncFavs.hasValue,
        ),
        Expanded(
          child: RefreshIndicator(
            onRefresh: () async {
              ref.invalidate(thuKitNewsFavoritesProvider);
              await ref.read(thuKitNewsFavoritesProvider.future).catchError(
                (_) => throw StateError('refresh'),
              ).then<void>((_) {}, onError: (_) {});
            },
            child: asyncFavs.when(
              skipLoadingOnRefresh: true,
              skipLoadingOnReload: true,
              loading: () => const SingleChildScrollView(
                physics: AlwaysScrollableScrollPhysics(),
                child: ThudoNewsFeedSkeleton(showBanner: false),
              ),
              error: (error, _) => _ErrorRetry(
                message: newsFailureMessage(error),
                onRetry: () => ref.invalidate(thuKitNewsFavoritesProvider),
              ),
              data: (result) {
                final articles = result.data.articles;
                if (articles.isEmpty) {
                  return ListView(
                    physics: const AlwaysScrollableScrollPhysics(),
                    children: const [
                      SizedBox(height: 60),
                      Center(
                        child: ThudoEmptyStateCard(
                          icon: Icons.star_outline_rounded,
                          title: '暂无收藏通知',
                          subtitle: '点击任意公告右侧星标即可加入收藏列表。',
                          compact: true,
                        ),
                      ),
                    ],
                  );
                }
                return ListView.separated(
                    physics: const AlwaysScrollableScrollPhysics(),
                    itemCount: articles.length,
                    separatorBuilder: (_, _) => const SizedBox(height: 8),
                    itemBuilder: (context, index) =>
                        _buildArticleCard(articles[index], index),
                  );
              },
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildSubscriptionsTab() {
    final asyncSubs = ref.watch(thuKitNewsSubscriptionsProvider);
    final scheme = Theme.of(context).colorScheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        ThudoFixedProgressSlot(
          active: asyncSubs.isLoading && asyncSubs.hasValue,
        ),
        Expanded(
          child: RefreshIndicator(
            onRefresh: () async {
              ref.invalidate(thuKitNewsSubscriptionsProvider);
              await ref.read(thuKitNewsSubscriptionsProvider.future).then<void>(
                (_) {},
                onError: (_) {},
              );
            },
            child: asyncSubs.when(
              skipLoadingOnRefresh: true,
              skipLoadingOnReload: true,
              loading: () => const SingleChildScrollView(
                physics: AlwaysScrollableScrollPhysics(),
                child: ThudoListSkeleton(itemCount: 4, showLeadingAccent: true),
              ),
              error: (error, _) => _ErrorRetry(
                message: newsFailureMessage(error),
                onRetry: () => ref.invalidate(thuKitNewsSubscriptionsProvider),
              ),
              data: (result) {
                final rules = result.data.rules;
                if (rules.isEmpty) {
                  return ListView(
                    physics: const AlwaysScrollableScrollPhysics(),
                    children: [
                      const SizedBox(height: 60),
                      Center(
                        child: ThudoEmptyStateCard(
                          icon: Icons.notifications_active_outlined,
                          title: '尚未配置订阅规则',
                          subtitle: '按栏目、发布单位或关键词定制你的信息门户通知提醒。',
                          actionLabel: '添加订阅',
                          onAction: _openAddSubscriptionDialog,
                          compact: true,
                        ),
                      ),
                    ],
                  );
                }
                return ListView.separated(
                    physics: const AlwaysScrollableScrollPhysics(),
                    itemCount: rules.length,
                    separatorBuilder: (_, _) => const SizedBox(height: 8),
          itemBuilder: (context, index) {
            final rule = rules[index];
            final busy = _busySubscriptionHashes.contains(
              identityHashCode(rule.reference),
            );
            final ruleAccent = _newsChannelAccentColor(
              context,
              rule.channels.isNotEmpty ? rule.channels.first : rule.title,
            );
            final hasPills =
                rule.channels.isNotEmpty ||
                rule.sources.isNotEmpty ||
                rule.keyword.trim().isNotEmpty;
            return overview.ThudoSurface(
              leadingAccentColor: ruleAccent,
              padding: const EdgeInsets.fromLTRB(16, 13, 12, 13),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Expanded(
                              child: Text(
                                rule.title,
                                style: Theme.of(context).textTheme.titleMedium
                                    ?.copyWith(fontWeight: FontWeight.w700),
                              ),
                            ),
                            const SizedBox(width: 8),
                            const ThudoStatusPill(
                              icon: Icons.notifications_active_outlined,
                              label: '已订阅',
                              tone: ThudoStatusTone.primary,
                              compact: true,
                            ),
                          ],
                        ),
                        if (hasPills) ...[
                          const SizedBox(height: 8),
                          Wrap(
                            spacing: 6,
                            runSpacing: 6,
                            children: [
                              for (final ch in rule.channels)
                                ThudoStatusPill(
                                  icon: Icons.tag_rounded,
                                  label: '栏目：$ch',
                                  tone: ThudoStatusTone.primary,
                                  compact: true,
                                ),
                              for (final src in rule.sources)
                                ThudoStatusPill(
                                  icon: Icons.apartment_rounded,
                                  label: '发布单位：$src',
                                  tone: ThudoStatusTone.info,
                                  compact: true,
                                ),
                              if (rule.keyword.trim().isNotEmpty)
                                ThudoStatusPill(
                                  icon: Icons.search_rounded,
                                  label: '关键词：${rule.keyword.trim()}',
                                  tone: ThudoStatusTone.warning,
                                  compact: true,
                                ),
                            ],
                          ),
                        ],
                      ],
                    ),
                  ),
                  const SizedBox(width: 8),
                  ThudoIconButton(
                    key: ValueKey('news-subscription-remove-$index'),
                    tooltip: '删除订阅',
                    onPressed: busy ? null : () => _removeSubscription(rule),
                    icon: busy
                        ? const ThudoActivityIndicator(size: 16)
                        : Icon(
                            Icons.delete_outline,
                            color: scheme.error,
                          ),
                  ),
                ],
                  ),
                );
              },
            );
              },
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildArticleCard(sdk.NewsArticle article, int index) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final tokens = ThudoThemeExtension.of(context);
    final busy = _busyFavoriteHashes.contains(
      identityHashCode(article.reference),
    );
    final channel = article.channel.trim();
    final source = article.source.trim();
    final publishedAt = article.publishedAt.trim();
    final parsedDate = _parseNewsDate(publishedAt);
    final isRecent = _isRecentNewsDate(publishedAt, parsedDate);
    final channelTone = _newsChannelTone(channel);
    final externalUrl = _normalizeInfoUrl(
      widget.externalUrlResolver?.call(article) ?? '',
    );
    final isPdf = externalUrl.isNotEmpty && _isPdfUrl(externalUrl);
    final accentColor = article.favorited
        ? tokens.warning
        : _newsChannelAccentColor(context, channel.isNotEmpty ? channel : source);

    return overview.ThudoSurface(
      leadingAccentColor: accentColor,
      padding: const EdgeInsets.fromLTRB(12, 9, 8, 9),
      onTap: () => unawaited(_openArticleDetail(article)),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          if (parsedDate != null) ...[
            ThudoTearOffDateBadge(
              topLabel: '${parsedDate.month}月',
              dayText: parsedDate.day.toString().padLeft(2, '0'),
              bottomLabel: parsedDate.year != null ? '${parsedDate.year}' : null,
              accentColor: accentColor,
              width: 42,
              compact: true,
            ),
            const SizedBox(width: 10),
          ],
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.center,
                  children: [
                    if (isRecent) ...[
                      ThudoPulseDot(
                        color: accentColor,
                        size: 6,
                        animate: false,
                      ),
                      const SizedBox(width: 6),
                    ],
                    Expanded(
                      child: Text(
                        article.title,
                        style: theme.textTheme.titleMedium?.copyWith(
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                  ],
                ),
                if (channel.isNotEmpty ||
                    source.isNotEmpty ||
                    publishedAt.isNotEmpty ||
                    externalUrl.isNotEmpty ||
                    article.favorited) ...[
                  const SizedBox(height: 5),
                  Wrap(
                    spacing: 6,
                    runSpacing: 4,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      if (channel.isNotEmpty)
                        ThudoStatusPill(
                          label: channel,
                          tone: channelTone,
                          compact: true,
                        ),
                      if (source.isNotEmpty)
                        ThudoStatusPill(
                          icon: Icons.apartment_rounded,
                          label: source,
                          tone: ThudoStatusTone.neutral,
                          compact: true,
                        ),
                      if (externalUrl.isNotEmpty)
                        ThudoStatusPill(
                          icon: isPdf
                              ? Icons.picture_as_pdf_outlined
                              : Icons.open_in_new_rounded,
                          label: isPdf ? 'PDF 简报' : '外链',
                          tone: isPdf
                              ? ThudoStatusTone.warning
                              : ThudoStatusTone.info,
                          compact: true,
                        ),
                      if (article.favorited)
                        const ThudoStatusPill(
                          icon: Icons.star_rounded,
                          label: '已收藏',
                          tone: ThudoStatusTone.warning,
                          compact: true,
                        ),
                      if (publishedAt.isNotEmpty)
                        Text(
                          publishedAt,
                          style: theme.textTheme.labelSmall?.copyWith(
                            color: scheme.onSurfaceVariant,
                            fontFeatures: const [FontFeature.tabularFigures()],
                          ),
                        ),
                    ],
                  ),
                ],
              ],
            ),
          ),
          if (externalUrl.isNotEmpty) ...[
            const SizedBox(width: 4),
            ThudoIconButton(
              key: ValueKey('news-article-external-$index'),
              tooltip: isPdf ? '打开 PDF 简报' : '在 WebView 中打开外链',
              onPressed: () => unawaited(
                _openNewsExternalUrl(
                  context,
                  title: article.title,
                  url: externalUrl,
                ),
              ),
              icon: Icon(
                isPdf
                    ? Icons.picture_as_pdf_outlined
                    : Icons.open_in_new_rounded,
                size: 18,
                color: scheme.primary,
              ),
            ),
          ],
          const SizedBox(width: 6),
          ThudoIconButton(
            key: ValueKey('news-favorite-toggle-$index'),
            tooltip: article.favorited ? '取消收藏' : '收藏',
            onPressed: busy ? null : () => _toggleFavorite(article),
            icon: busy
                ? const ThudoActivityIndicator(size: 16)
                : Icon(
                    article.favorited
                        ? Icons.star_rounded
                        : Icons.star_outline_rounded,
                    color: article.favorited ? tokens.warning : null,
                  ),
          ),
        ],
      ),
    );
  }
}

/// Detail dialog for one INFO news article with like status (`newsIsLike`),
/// like toggle (`setNewsLike`), favorite toggle, enriched [info_sdk.InfoNewsDetail]
/// metadata (subtitle, tags, native English, related apps/links/recent news),
/// AI translation with quality feedback (`submitAiTranslateFeedback`), and
/// native attachment downloads (`downloadNewsAttachment`).
class ThuKitNewsDetailDialog extends ConsumerStatefulWidget {
  const ThuKitNewsDetailDialog({
    super.key,
    required this.article,
    this.xxid,
    this.enrichedDetail,
    this.enrichedDetailLoader,
    this.savePathPicker,
    this.articleIdResolver,
    this.attachmentFileIdResolver,
    this.onToggleFavorite,
  });

  final sdk.NewsArticle article;
  final String? xxid;
  final info_sdk.InfoNewsDetail? enrichedDetail;
  final Future<info_sdk.InfoNewsDetail?> Function(String xxid)?
  enrichedDetailLoader;
  final Future<String?> Function(String suggestedName)? savePathPicker;
  final String? Function(sdk.NewsArticle article, sdk.NewsArticleDetail detail)?
  articleIdResolver;
  final String? Function(
    sdk.NewsAttachment attachment,
    int index,
    sdk.NewsArticleDetail detail,
  )?
  attachmentFileIdResolver;
  final Future<bool?> Function()? onToggleFavorite;

  @override
  ConsumerState<ThuKitNewsDetailDialog> createState() =>
      _ThuKitNewsDetailDialogState();
}

class _ThuKitNewsDetailDialogState
    extends ConsumerState<ThuKitNewsDetailDialog> {
  sdk.NewsArticleDetail? _detail;
  info_sdk.InfoNewsDetail? _enrichedDetail;
  bool _loading = true;
  String? _error;
  bool _favorited = false;
  bool? _liked;
  bool _togglingLike = false;
  String? _resolvedXxid;
  bool _translating = false;
  Map<String, dynamic>? _aiTranslation;
  String? _aiTranslateError;
  bool _showNativeEnglish = false;
  String? _selectedFeedbackResult;
  final TextEditingController _feedbackSuggestionCtrl = TextEditingController();
  bool _submittingFeedback = false;
  bool _feedbackSubmitted = false;
  List<Map<String, dynamic>> _mediaItems = const <Map<String, dynamic>>[];
  final Set<int> _downloadingAttachments = <int>{};

  @override
  void initState() {
    super.initState();
    _favorited = widget.article.favorited;
    _resolvedXxid = widget.xxid ?? widget.enrichedDetail?.id;
    _enrichedDetail = widget.enrichedDetail;
    unawaited(Future<void>.microtask(_load));
  }

  @override
  void dispose() {
    _feedbackSuggestionCtrl.dispose();
    super.dispose();
  }

  String? _extractXxid(sdk.NewsArticleDetail detail) {
    final explicit =
        widget.xxid ?? widget.articleIdResolver?.call(widget.article, detail);
    if (explicit != null && explicit.trim().isNotEmpty) return explicit.trim();
    final match = RegExp(r'xxid=([A-Za-z0-9_-]+)').firstMatch(detail.contentHtml);
    return match?.group(1);
  }

  String? _extractAttachmentFileId(
    sdk.NewsAttachment attachment,
    int index,
    sdk.NewsArticleDetail detail,
  ) {
    final explicit = widget.attachmentFileIdResolver?.call(
      attachment,
      index,
      detail,
    );
    if (explicit != null && explicit.trim().isNotEmpty) return explicit.trim();
    final matches = RegExp(
      r'fileId=([A-Za-z0-9_-]+)',
    ).allMatches(detail.contentHtml).toList(growable: false);
    if (index < matches.length) {
      return matches[index].group(1);
    }
    return null;
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final read = await ref.read(thuKitNewsReadProvider.future);
      final result = await read.article(
        reference: widget.article.reference,
        policy: provenance.ReadPolicy.preferFreshCache,
      );
      if (!mounted) return;
      final detail = result.data;
      final xxid = _extractXxid(detail);
      setState(() {
        _detail = detail;
        _resolvedXxid = xxid;
        _loading = false;
      });
      if (xxid != null) {
        unawaited(_loadLikeState(xxid));
        unawaited(_loadMedia(xxid));
        if (_enrichedDetail == null && widget.enrichedDetailLoader != null) {
          unawaited(_loadEnrichedDetail(xxid));
        }
      }
    } on Object catch (error) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = newsFailureMessage(error);
      });
    }
  }

  Future<void> _loadEnrichedDetail(String xxid) async {
    try {
      final enriched = await widget.enrichedDetailLoader?.call(xxid);
      if (!mounted || enriched == null) return;
      setState(() => _enrichedDetail = enriched);
    } on Object {
      // Enriched detail metadata is best-effort.
    }
  }

  Future<void> _loadLikeState(String xxid) async {
    try {
      final actions = await ref.read(thuKitNewsActionsProvider.future);
      final liked = await actions.newsIsLike(xxid);
      if (!mounted) return;
      setState(() => _liked = liked);
    } on Object {
      // Like state is best-effort.
    }
  }

  Future<void> _loadMedia(String xxid) async {
    try {
      final gateway = await ref.read(thuKitInfoPortalProvider.future);
      final rows = await gateway.newsMedia(<String>[xxid]);
      if (!mounted || rows.isEmpty) return;
      setState(() => _mediaItems = rows);
    } on Object {
      // Media metadata is best-effort.
    }
  }

  Future<void> _runAiTranslate() async {
    final xxid = _resolvedXxid;
    if (xxid == null || _translating) return;
    setState(() {
      _translating = true;
      _aiTranslateError = null;
      _selectedFeedbackResult = null;
      _feedbackSubmitted = false;
      _feedbackSuggestionCtrl.clear();
    });
    try {
      final gateway = await ref.read(thuKitInfoPortalProvider.future);
      final result = await gateway.aiTranslateNews(xxid);
      if (!mounted) return;
      setState(() {
        _aiTranslation = result;
        _translating = false;
      });
    } on Object catch (error) {
      if (!mounted) return;
      setState(() {
        _translating = false;
        _aiTranslateError = infoPortalFailureMessage(error);
      });
      showThudoToast(context, _aiTranslateError!, isError: true);
    }
  }

  Future<void> _submitAiTranslateFeedback() async {
    final results = _selectedFeedbackResult;
    if (results == null || _submittingFeedback || _feedbackSubmitted) return;
    final ywidFromPayload = _aiTranslation != null
        ? _extractTranslationField(_aiTranslation!, const [
            'ywid',
            'translateId',
            'id',
            'xxid',
          ])
        : '';
    final ywid = ywidFromPayload.isNotEmpty
        ? ywidFromPayload
        : (_resolvedXxid ?? '');
    if (ywid.isEmpty) return;
    final suggestion = _feedbackSuggestionCtrl.text.trim();
    setState(() => _submittingFeedback = true);
    try {
      final client = await ref.read(thuKitClientProvider.future);
      final status = await ThuKitFailure.guard(
        () => client.infoPortal.submitAiTranslateFeedback(
          ywid,
          results: results,
          suggestion: suggestion.isEmpty ? null : suggestion,
        ),
      );
      if (!mounted) return;
      if (status == 'accepted') {
        setState(() {
          _submittingFeedback = false;
          _feedbackSubmitted = true;
        });
        showThudoToast(context, '感谢反馈，已提交翻译质量评价');
      } else if (status == 'login_required') {
        setState(() => _submittingFeedback = false);
        showThudoToast(context, '登录状态已失效，请重新登录后重试', isError: true);
      } else {
        setState(() => _submittingFeedback = false);
        showThudoToast(context, '反馈暂未被接收，请稍后重试', isError: true);
      }
    } on Object catch (error) {
      if (!mounted) return;
      setState(() => _submittingFeedback = false);
      showThudoToast(context, infoPortalFailureMessage(error), isError: true);
    }
  }

  Future<void> _openRelatedApp(info_sdk.NewsRelatedApp app) async {
    final appId = app.id.trim();
    if (appId.isEmpty) return;
    String targetUrl;
    try {
      final gateway = await ref.read(thuKitInfoPortalProvider.future);
      targetUrl = await gateway.resolveAppRedirectUrl(appId);
    } on Object {
      targetUrl = CampusWebViewRegistry.infoRoamingUrl(appId);
    }
    if (!mounted) return;
    await _openNewsExternalUrl(
      context,
      title: app.name.isEmpty ? '关联应用' : app.name,
      url: targetUrl,
      subtitle: app.departmentName?.trim().isNotEmpty == true
          ? '信息门户关联应用 · ${app.departmentName!.trim()}'
          : '信息门户关联应用',
    );
  }

  Future<void> _toggleLike() async {
    final xxid = _resolvedXxid;
    if (xxid == null || _togglingLike) return;
    final desired = !(_liked ?? false);
    setState(() => _togglingLike = true);
    try {
      final actions = await ref.read(thuKitNewsActionsProvider.future);
      await actions.setNewsLike(xxid, liked: desired);
      if (!mounted) return;
      setState(() {
        _liked = desired;
        _togglingLike = false;
      });
      showThudoToast(context, desired ? '已点赞' : '已取消点赞');
    } on Object catch (error) {
      if (!mounted) return;
      setState(() => _togglingLike = false);
      showThudoToast(context, newsFailureMessage(error), isError: true);
    }
  }

  Future<void> _downloadAttachment(
    sdk.NewsAttachment attachment,
    int index,
    String fileId,
  ) async {
    if (_downloadingAttachments.contains(index)) return;
    setState(() => _downloadingAttachments.add(index));
    try {
      final actions = await ref.read(thuKitNewsActionsProvider.future);
      final downloaded = await actions.downloadNewsAttachment(fileId);
      if (!mounted) return;
      final suggestedName =
          (downloaded.filename?.trim().isNotEmpty == true
                  ? downloaded.filename!.trim()
                  : attachment.name.trim().isNotEmpty
                  ? attachment.name.trim()
                  : 'attachment_$fileId');
      final savePath = widget.savePathPicker != null
          ? await widget.savePathPicker!(suggestedName)
          : (await getSaveLocation(suggestedName: suggestedName))?.path;
      if (!mounted) return;
      if (savePath != null && savePath.trim().isNotEmpty) {
        await File(savePath).writeAsBytes(downloaded.bytes, flush: true);
        if (!mounted) return;
        showThudoToast(context, '已保存附件：$suggestedName');
      }
    } on Object catch (error) {
      if (mounted) {
        showThudoToast(context, newsFailureMessage(error), isError: true);
      }
    } finally {
      if (mounted) {
        setState(() => _downloadingAttachments.remove(index));
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final detail = _detail;
    final enriched = _enrichedDetail;
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final tokens = ThudoThemeExtension.of(context);
    final subtitle = enriched?.subtitle?.trim() ?? '';
    final channel = (enriched?.channelName?.trim().isNotEmpty == true
            ? enriched!.channelName!
            : enriched?.categoryName?.trim().isNotEmpty == true
            ? enriched!.categoryName!
            : widget.article.channel)
        .trim();
    final source = (enriched?.departmentName?.trim().isNotEmpty == true
            ? enriched!.departmentName!
            : widget.article.source)
        .trim();
    final publishedAt = (enriched?.publishedAt?.trim().isNotEmpty == true
            ? enriched!.publishedAt!
            : widget.article.publishedAt)
        .trim();
    final tags = enriched?.tags
            .map((t) => t.trim())
            .where((t) => t.isNotEmpty)
            .toList(growable: false) ??
        const <String>[];
    final hasNativeEnglish = enriched?.hasNativeEnglish == true;
    final nativeEnglishTitle = enriched?.titleEn?.trim() ?? '';
    final nativeEnglishBody = enriched?.contentEnHtml?.trim() ?? '';
    final hasNativeEnglishContent =
        nativeEnglishTitle.isNotEmpty || nativeEnglishBody.isNotEmpty;
    final relatedApps = enriched?.relatedApps ?? const <info_sdk.NewsRelatedApp>[];
    final relatedLinks =
        enriched?.relatedLinks ?? const <info_sdk.NewsRelatedLink>[];
    final recentRelatedNews =
        enriched?.recentRelatedNews ?? const <info_sdk.NewsRelatedRecentItem>[];
    final channelTone = _newsChannelTone(channel);
    final accentColor = _favorited
        ? tokens.warning
        : _newsChannelAccentColor(context, channel.isNotEmpty ? channel : source);
    final hasMeta =
        subtitle.isNotEmpty ||
        channel.isNotEmpty ||
        source.isNotEmpty ||
        publishedAt.isNotEmpty ||
        hasNativeEnglish ||
        tags.isNotEmpty ||
        _favorited ||
        _liked == true;

    return ServiceFeatureFrame(
      title: Text(
        detail?.title.isNotEmpty == true ? detail!.title : widget.article.title,
      ),
      actions: [
        if (_resolvedXxid != null)
          ThudoIconButton(
            key: const ValueKey('news-detail-like-button'),
            tooltip: _liked == true ? '取消点赞' : '点赞',
            onPressed: _togglingLike ? null : _toggleLike,
            icon: _togglingLike
                ? const ThudoActivityIndicator(size: 16)
                : Icon(
                    _liked == true
                        ? Icons.thumb_up_rounded
                        : Icons.thumb_up_outlined,
                    color: _liked == true ? scheme.primary : null,
                  ),
          ),
        if (_resolvedXxid != null)
          _foruiButton(
            context,
            key: const ValueKey('news-detail-ai-translate-button'),
            variant: FButtonVariant.secondary,
            onPress: _translating ? null : _runAiTranslate,
            prefix: _translating
                ? const ThudoActivityIndicator(size: 14)
                : const Icon(Icons.translate_rounded, size: 15),
            child: const Text('AI 翻译'),
          ),
        if (widget.onToggleFavorite != null)
          ThudoIconButton(
            key: const ValueKey('news-detail-favorite-button'),
            tooltip: _favorited ? '取消收藏' : '收藏',
            onPressed: () async {
              final next = await widget.onToggleFavorite!();
              if (next != null && mounted) {
                setState(() => _favorited = next);
              }
            },
            icon: Icon(
              _favorited ? Icons.star_rounded : Icons.star_outline_rounded,
              color: _favorited ? tokens.warning : null,
            ),
          ),
        const ServiceCloseButton(),
      ],
      content: Builder(
        builder: (dialogContext) {
          final viewport = MediaQuery.sizeOf(dialogContext);
          final dialogWidth = (viewport.width * 0.86).clamp(320.0, 780.0);
          final dialogHeight = (viewport.height * 0.74).clamp(360.0, 720.0);
          return SizedBox(
            width: dialogWidth,
            height: dialogHeight,
        child: _loading
            ? const ThudoDetailDialogSkeleton()
            : _error != null
            ? _ErrorRetry(message: _error!, onRetry: _load)
            : SingleChildScrollView(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    if (hasMeta) ...[
                      overview.ThudoSurface(
                        tone: overview.ThudoSurfaceTone.subtle,
                        leadingAccentColor: accentColor,
                        padding: const EdgeInsets.fromLTRB(14, 10, 14, 10),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            if (subtitle.isNotEmpty) ...[
                              Text(
                                subtitle,
                                key: const ValueKey('news-detail-subtitle'),
                                style: theme.textTheme.titleSmall?.copyWith(
                                  color: scheme.onSurfaceVariant,
                                  fontWeight: FontWeight.w500,
                                ),
                              ),
                              const SizedBox(height: 8),
                            ],
                            Wrap(
                              spacing: 6,
                              runSpacing: 6,
                              crossAxisAlignment: WrapCrossAlignment.center,
                              children: [
                                if (channel.isNotEmpty)
                                  ThudoStatusPill(
                                    label: channel,
                                    tone: channelTone,
                                    compact: true,
                                  ),
                                if (source.isNotEmpty)
                                  ThudoStatusPill(
                                    icon: Icons.apartment_rounded,
                                    label: source,
                                    tone: ThudoStatusTone.neutral,
                                    compact: true,
                                  ),
                                if (publishedAt.isNotEmpty)
                                  Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      Icon(
                                        Icons.schedule_rounded,
                                        size: 13,
                                        color: scheme.onSurfaceVariant,
                                      ),
                                      const SizedBox(width: 4),
                                      Text(
                                        publishedAt,
                                        style: theme.textTheme.labelSmall
                                            ?.copyWith(
                                              color: scheme.onSurfaceVariant,
                                              fontFeatures: const [
                                                FontFeature.tabularFigures(),
                                              ],
                                            ),
                                      ),
                                    ],
                                  ),
                                if (hasNativeEnglish)
                                  const ThudoStatusPill(
                                    key: ValueKey('news-detail-native-en-pill'),
                                    icon: Icons.language_rounded,
                                    label: '含官方英文版',
                                    tone: ThudoStatusTone.info,
                                    compact: true,
                                  ),
                                if (hasNativeEnglish && hasNativeEnglishContent)
                                  ThudoFilterPill(
                                    key: const ValueKey(
                                      'news-detail-native-en-toggle',
                                    ),
                                    label: _showNativeEnglish
                                        ? '收起英文版'
                                        : '查看英文版',
                                    selected: _showNativeEnglish,
                                    expand: false,
                                    onPressed: () => setState(
                                      () => _showNativeEnglish =
                                          !_showNativeEnglish,
                                    ),
                                  ),
                                if (_favorited)
                                  const ThudoStatusPill(
                                    icon: Icons.star_rounded,
                                    label: '已收藏',
                                    tone: ThudoStatusTone.warning,
                                    compact: true,
                                  ),
                                if (_liked == true)
                                  const ThudoStatusPill(
                                    icon: Icons.thumb_up_rounded,
                                    label: '已点赞',
                                    tone: ThudoStatusTone.primary,
                                    compact: true,
                                  ),
                              ],
                            ),
                            if (tags.isNotEmpty) ...[
                              const SizedBox(height: 8),
                              Wrap(
                                key: const ValueKey('news-detail-tags'),
                                spacing: 6,
                                runSpacing: 6,
                                children: [
                                  for (final tag in tags)
                                    ThudoStatusPill(
                                      icon: Icons.local_offer_outlined,
                                      label: tag,
                                      tone: ThudoStatusTone.neutral,
                                      compact: true,
                                    ),
                                ],
                              ),
                            ],
                          ],
                        ),
                      ),
                      const SizedBox(height: 12),
                    ],
                    if (_showNativeEnglish && hasNativeEnglishContent) ...[
                      overview.ThudoSurface(
                        key: const ValueKey('news-detail-native-en-card'),
                        tone: overview.ThudoSurfaceTone.subtle,
                        leadingAccentColor: tokens.info,
                        padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Row(
                              children: [
                                Icon(
                                  Icons.language_rounded,
                                  size: 16,
                                  color: tokens.info,
                                ),
                                const SizedBox(width: 6),
                                Text(
                                  '官方英文版',
                                  style: theme.textTheme.titleSmall?.copyWith(
                                    fontWeight: FontWeight.w700,
                                    color: tokens.info,
                                  ),
                                ),
                              ],
                            ),
                            if (nativeEnglishTitle.isNotEmpty) ...[
                              const SizedBox(height: 6),
                              SelectableText(
                                nativeEnglishTitle,
                                style: theme.textTheme.titleSmall?.copyWith(
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ],
                            if (nativeEnglishBody.isNotEmpty) ...[
                              const SizedBox(height: 6),
                              SelectableText(
                                nativeEnglishBody.replaceAll(
                                  RegExp(r'<[^>]*>'),
                                  '',
                                ),
                                style: theme.textTheme.bodyMedium?.copyWith(
                                  height: 1.55,
                                ),
                              ),
                            ],
                          ],
                        ),
                      ),
                      const SizedBox(height: 12),
                    ],
                    if (_mediaItems.isNotEmpty) ...[
                      _NewsDetailMediaStrip(
                        key: const ValueKey('news-detail-media-strip'),
                        mediaItems: _mediaItems,
                      ),
                      const SizedBox(height: 12),
                    ],
                    AnimatedSize(
                      duration: ThudoMotion.durationOf(
                        context,
                        ThudoMotion.normal,
                      ),
                      curve: ThudoMotion.standard,
                      alignment: Alignment.topCenter,
                      child: ThudoAnimatedSwitcher(
                        child: _translating
                            ? Padding(
                                key: const ValueKey(
                                  'news-detail-ai-translation-loading',
                                ),
                                padding: const EdgeInsets.only(bottom: 12),
                                child: ThudoShimmerScope(
                                  child: overview.ThudoSurface(
                                    tone: overview.ThudoSurfaceTone.subtle,
                                    leadingAccentColor: scheme.primary,
                                    padding: const EdgeInsets.fromLTRB(
                                      14,
                                      12,
                                      14,
                                      12,
                                    ),
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.stretch,
                                      children: [
                                        Row(
                                          children: [
                                            Icon(
                                              Icons.translate_rounded,
                                              size: 16,
                                              color: scheme.primary,
                                            ),
                                            const SizedBox(width: 6),
                                            Text(
                                              'AI 翻译中…',
                                              style: theme.textTheme.titleSmall
                                                  ?.copyWith(
                                                    fontWeight: FontWeight.w700,
                                                    color: scheme.primary,
                                                  ),
                                            ),
                                          ],
                                        ),
                                        const SizedBox(height: 10),
                                        const ThudoSkeletonLine(
                                          widthFactor: 0.72,
                                          height: 13,
                                        ),
                                        const SizedBox(height: 8),
                                        const ThudoSkeletonLine(
                                          widthFactor: 0.96,
                                          height: 12,
                                        ),
                                        const SizedBox(height: 8),
                                        const ThudoSkeletonLine(
                                          widthFactor: 0.84,
                                          height: 12,
                                        ),
                                      ],
                                    ),
                                  ),
                                ),
                              )
                            : _aiTranslation != null
                            ? Padding(
                                key: const ValueKey(
                                  'news-detail-ai-translation-ready',
                                ),
                                padding: const EdgeInsets.only(bottom: 12),
                                child: Builder(
                                  builder: (context) {
                                    final translated =
                                        extractNewsTranslationFields(
                                          _aiTranslation!,
                                        );
                                    final translatedTitle = translated.title;
                                    final translatedBody = translated.body;
                                    return overview.ThudoSurface(
                                      key: const ValueKey(
                                        'news-detail-ai-translation-card',
                                      ),
                                      tone: overview.ThudoSurfaceTone.subtle,
                                      leadingAccentColor: scheme.primary,
                                      padding: const EdgeInsets.fromLTRB(
                                        14,
                                        12,
                                        14,
                                        12,
                                      ),
                                      child: Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.stretch,
                                        children: [
                                          Row(
                                            children: [
                                              Icon(
                                                Icons.translate_rounded,
                                                size: 16,
                                                color: scheme.primary,
                                              ),
                                              const SizedBox(width: 6),
                                              Text(
                                                'AI 翻译',
                                                style: theme
                                                    .textTheme
                                                    .titleSmall
                                                    ?.copyWith(
                                                      fontWeight:
                                                          FontWeight.w700,
                                                      color: scheme.primary,
                                                    ),
                                              ),
                                            ],
                                          ),
                                          if (translatedTitle.isNotEmpty) ...[
                                            const SizedBox(height: 6),
                                            SelectableText(
                                              translatedTitle,
                                              style: theme.textTheme.titleSmall
                                                  ?.copyWith(
                                                    fontWeight: FontWeight.w600,
                                                  ),
                                            ),
                                          ],
                                          if (translatedBody.isNotEmpty) ...[
                                            const SizedBox(height: 6),
                                            SelectableText(
                                              translatedBody.replaceAll(
                                                RegExp(r'<[^>]*>'),
                                                '',
                                              ),
                                              style: theme.textTheme.bodyMedium
                                                  ?.copyWith(height: 1.55),
                                            ),
                                          ] else if (translatedTitle
                                              .isEmpty) ...[
                                            const SizedBox(height: 6),
                                            Text(
                                              '暂无可展示的翻译内容',
                                              style: theme.textTheme.bodySmall
                                                  ?.copyWith(
                                                    color:
                                                        scheme.onSurfaceVariant,
                                                  ),
                                            ),
                                          ],
                                          const SizedBox(height: 10),
                                          _buildAiFeedbackBar(context),
                                        ],
                                      ),
                                    );
                                  },
                                ),
                              )
                            : const SizedBox.shrink(
                                key: ValueKey('news-detail-ai-translation-empty'),
                              ),
                      ),
                    ),
                    overview.ThudoSurface(
                      tone: overview.ThudoSurfaceTone.raised,
                      padding: const EdgeInsets.fromLTRB(16, 14, 16, 8),
                      child: SelectionArea(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            for (final paragraph in _splitNewsParagraphs(
                              detail!.summary.isNotEmpty
                                  ? detail.summary
                                  : detail.contentHtml.replaceAll(
                                      RegExp(r'<[^>]*>'),
                                      '',
                                    ),
                            ))
                              Padding(
                                padding: const EdgeInsets.only(bottom: 10),
                                child: Text(
                                  paragraph,
                                  style: theme.textTheme.bodyMedium?.copyWith(
                                    height: 1.68,
                                  ),
                                ),
                              ),
                          ],
                        ),
                      ),
                    ),
                    if (detail.attachments.isNotEmpty) ...[
                      const SizedBox(height: 16),
                      Row(
                        children: [
                          Icon(
                            Icons.attach_file_rounded,
                            size: 16,
                            color: scheme.primary,
                          ),
                          const SizedBox(width: 6),
                          Text(
                            '附件（${detail.attachments.length}）',
                            style: theme.textTheme.titleSmall?.copyWith(
                              fontWeight: FontWeight.w700,
                              fontFeatures: const [
                                FontFeature.tabularFigures(),
                              ],
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 8),
                      for (var i = 0; i < detail.attachments.length; i++)
                        Builder(
                          builder: (context) {
                            final att = detail.attachments[i];
                            final fileId = _extractAttachmentFileId(
                              att,
                              i,
                              detail,
                            );
                            final downloading =
                                _downloadingAttachments.contains(i);
                            return Padding(
                              padding: const EdgeInsets.only(bottom: 8),
                              child: overview.ThudoSurface(
                                tone: overview.ThudoSurfaceTone.subtle,
                                leadingAccentColor: scheme.primary,
                                padding: const EdgeInsets.fromLTRB(
                                  14,
                                  10,
                                  12,
                                  10,
                                ),
                                child: Row(
                                  children: [
                                    Container(
                                      width: 30,
                                      height: 30,
                                      alignment: Alignment.center,
                                      decoration: BoxDecoration(
                                        color: scheme.primary.withValues(
                                          alpha: 0.12,
                                        ),
                                        borderRadius: BorderRadius.circular(8),
                                      ),
                                      child: Icon(
                                        Icons.description_outlined,
                                        size: 16,
                                        color: scheme.primary,
                                      ),
                                    ),
                                    const SizedBox(width: 10),
                                    Expanded(
                                      child: Text(
                                        att.name,
                                        style: theme.textTheme.bodyMedium
                                            ?.copyWith(
                                              fontWeight: FontWeight.w500,
                                            ),
                                      ),
                                    ),
                                    if (fileId != null) ...[
                                      const SizedBox(width: 8),
                                      _foruiButton(
                                        context,
                                        key: ValueKey(
                                          'news-attachment-download-$i',
                                        ),
                                        variant: FButtonVariant.secondary,
                                        onPress: downloading
                                            ? null
                                            : () => _downloadAttachment(
                                                att,
                                                i,
                                                fileId,
                                              ),
                                        prefix: downloading
                                            ? const ThudoActivityIndicator(
                                                size: 14,
                                              )
                                            : const Icon(
                                                Icons.download_outlined,
                                                size: 15,
                                              ),
                                        child: const Text('下载附件'),
                                      ),
                                    ],
                                  ],
                                ),
                              ),
                            );
                          },
                        ),
                    ],
                    if (relatedApps.isNotEmpty) ...[
                      const SizedBox(height: 16),
                      _buildDetailSectionHeader(
                        context,
                        icon: Icons.apps_rounded,
                        title: '关联应用（${relatedApps.length}）',
                      ),
                      const SizedBox(height: 8),
                      for (var i = 0; i < relatedApps.length; i++)
                        Padding(
                          padding: const EdgeInsets.only(bottom: 8),
                          child: overview.ThudoSurface(
                            key: ValueKey('news-detail-related-app-$i'),
                            tone: overview.ThudoSurfaceTone.subtle,
                            leadingAccentColor: scheme.primary,
                            padding: const EdgeInsets.fromLTRB(14, 10, 10, 10),
                            onTap: () =>
                                unawaited(_openRelatedApp(relatedApps[i])),
                            child: Row(
                              children: [
                                Icon(
                                  Icons.apps_rounded,
                                  size: 18,
                                  color: scheme.primary,
                                ),
                                const SizedBox(width: 10),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        relatedApps[i].name.isEmpty
                                            ? '关联应用'
                                            : relatedApps[i].name,
                                        style: theme.textTheme.bodyMedium
                                            ?.copyWith(
                                              fontWeight: FontWeight.w600,
                                            ),
                                      ),
                                      if (relatedApps[i]
                                              .departmentName
                                              ?.trim()
                                              .isNotEmpty ==
                                          true) ...[
                                        const SizedBox(height: 2),
                                        Text(
                                          relatedApps[i].departmentName!.trim(),
                                          style: theme.textTheme.labelSmall
                                              ?.copyWith(
                                                color: scheme.onSurfaceVariant,
                                              ),
                                        ),
                                      ],
                                    ],
                                  ),
                                ),
                                Icon(
                                  Icons.open_in_new_rounded,
                                  size: 16,
                                  color: scheme.onSurfaceVariant,
                                ),
                              ],
                            ),
                          ),
                        ),
                    ],
                    if (relatedLinks.isNotEmpty) ...[
                      const SizedBox(height: 16),
                      _buildDetailSectionHeader(
                        context,
                        icon: Icons.link_rounded,
                        title: '关联链接（${relatedLinks.length}）',
                      ),
                      const SizedBox(height: 8),
                      for (var i = 0; i < relatedLinks.length; i++)
                        Builder(
                          builder: (context) {
                            final link = relatedLinks[i];
                            final url = _normalizeInfoUrl(link.url);
                            final isPdf = url.isNotEmpty && _isPdfUrl(url);
                            return Padding(
                              padding: const EdgeInsets.only(bottom: 8),
                              child: overview.ThudoSurface(
                                key: ValueKey('news-detail-related-link-$i'),
                                tone: overview.ThudoSurfaceTone.subtle,
                                leadingAccentColor: isPdf
                                    ? tokens.warning
                                    : tokens.info,
                                padding: const EdgeInsets.fromLTRB(
                                  14,
                                  10,
                                  10,
                                  10,
                                ),
                                onTap: url.isEmpty
                                    ? null
                                    : () => unawaited(
                                        _openNewsExternalUrl(
                                          context,
                                          title: link.title.isEmpty
                                              ? '关联链接'
                                              : link.title,
                                          url: url,
                                        ),
                                      ),
                                child: Row(
                                  children: [
                                    Icon(
                                      isPdf
                                          ? Icons.picture_as_pdf_outlined
                                          : Icons.link_rounded,
                                      size: 18,
                                      color: isPdf
                                          ? tokens.warning
                                          : tokens.info,
                                    ),
                                    const SizedBox(width: 10),
                                    Expanded(
                                      child: Text(
                                        link.title.isEmpty
                                            ? link.url
                                            : link.title,
                                        style: theme.textTheme.bodyMedium
                                            ?.copyWith(
                                              fontWeight: FontWeight.w500,
                                            ),
                                      ),
                                    ),
                                    if (url.isNotEmpty)
                                      Icon(
                                        Icons.open_in_new_rounded,
                                        size: 16,
                                        color: scheme.onSurfaceVariant,
                                      ),
                                  ],
                                ),
                              ),
                            );
                          },
                        ),
                    ],
                    if (recentRelatedNews.isNotEmpty) ...[
                      const SizedBox(height: 16),
                      _buildDetailSectionHeader(
                        context,
                        icon: Icons.article_outlined,
                        title: '同栏目近期推荐（${recentRelatedNews.length}）',
                      ),
                      const SizedBox(height: 8),
                      for (var i = 0; i < recentRelatedNews.length; i++)
                        Builder(
                          builder: (context) {
                            final item = recentRelatedNews[i];
                            final rawUrl = item.url?.trim() ?? '';
                            final targetUrl = rawUrl.isNotEmpty
                                ? _normalizeInfoUrl(rawUrl)
                                : (item.id.trim().isNotEmpty
                                      ? _infoNewsDetailUrl(item.id.trim())
                                      : '');
                            return Padding(
                              padding: const EdgeInsets.only(bottom: 8),
                              child: overview.ThudoSurface(
                                key: ValueKey('news-detail-recent-related-$i'),
                                tone: overview.ThudoSurfaceTone.subtle,
                                padding: const EdgeInsets.fromLTRB(
                                  14,
                                  10,
                                  10,
                                  10,
                                ),
                                onTap: targetUrl.isEmpty
                                    ? null
                                    : () => unawaited(
                                        _openNewsExternalUrl(
                                          context,
                                          title: item.title.isEmpty
                                              ? '近期推荐'
                                              : item.title,
                                          url: targetUrl,
                                          subtitle: '同栏目近期推荐',
                                        ),
                                      ),
                                child: Row(
                                  children: [
                                    Expanded(
                                      child: Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                          Text(
                                            item.title.isEmpty
                                                ? '未命名公告'
                                                : item.title,
                                            style: theme.textTheme.bodyMedium
                                                ?.copyWith(
                                                  fontWeight: FontWeight.w600,
                                                ),
                                          ),
                                          if ((item.departmentName
                                                      ?.trim()
                                                      .isNotEmpty ==
                                                  true) ||
                                              (item.publishedAt
                                                      ?.trim()
                                                      .isNotEmpty ==
                                                  true)) ...[
                                            const SizedBox(height: 4),
                                            Wrap(
                                              spacing: 8,
                                              runSpacing: 4,
                                              children: [
                                                if (item.departmentName
                                                        ?.trim()
                                                        .isNotEmpty ==
                                                    true)
                                                  Text(
                                                    item.departmentName!.trim(),
                                                    style: theme
                                                        .textTheme
                                                        .labelSmall
                                                        ?.copyWith(
                                                          color: scheme
                                                              .onSurfaceVariant,
                                                        ),
                                                  ),
                                                if (item.publishedAt
                                                        ?.trim()
                                                        .isNotEmpty ==
                                                    true)
                                                  Text(
                                                    item.publishedAt!.trim(),
                                                    style: theme
                                                        .textTheme
                                                        .labelSmall
                                                        ?.copyWith(
                                                          color: scheme
                                                              .onSurfaceVariant,
                                                          fontFeatures: const [
                                                            FontFeature.tabularFigures(),
                                                          ],
                                                        ),
                                                  ),
                                              ],
                                            ),
                                          ],
                                        ],
                                      ),
                                    ),
                                    if (targetUrl.isNotEmpty)
                                      Icon(
                                        Icons.chevron_right_rounded,
                                        size: 18,
                                        color: scheme.onSurfaceVariant,
                                      ),
                                  ],
                                ),
                              ),
                            );
                          },
                        ),
                    ],
                  ],
                ),
              ),
          );
        },
      ),
    );
  }

  Widget _buildDetailSectionHeader(
    BuildContext context, {
    required IconData icon,
    required String title,
  }) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return Row(
      children: [
        Icon(icon, size: 16, color: scheme.primary),
        const SizedBox(width: 6),
        Text(
          title,
          style: theme.textTheme.titleSmall?.copyWith(
            fontWeight: FontWeight.w700,
            fontFeatures: const [FontFeature.tabularFigures()],
          ),
        ),
      ],
    );
  }

  Widget _buildAiFeedbackBar(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    if (_feedbackSubmitted) {
      return const Align(
        alignment: Alignment.centerLeft,
        child: ThudoStatusPill(
          key: ValueKey('news-ai-feedback-submitted'),
          icon: Icons.check_circle_outline_rounded,
          label: '已提交翻译反馈',
          tone: ThudoStatusTone.success,
          compact: true,
        ),
      );
    }
    return Column(
      key: const ValueKey('news-ai-feedback-bar'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Wrap(
          spacing: 6,
          runSpacing: 6,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            Text(
              '翻译质量反馈',
              style: theme.textTheme.labelSmall?.copyWith(
                color: scheme.onSurfaceVariant,
                fontWeight: FontWeight.w600,
              ),
            ),
            ThudoFilterPill(
              key: const ValueKey('news-ai-feedback-1'),
              label: '准确',
              selected: _selectedFeedbackResult == '1',
              expand: false,
              onPressed: _submittingFeedback
                  ? null
                  : () => setState(
                      () => _selectedFeedbackResult =
                          _selectedFeedbackResult == '1' ? null : '1',
                    ),
            ),
            ThudoFilterPill(
              key: const ValueKey('news-ai-feedback-2'),
              label: '一般',
              selected: _selectedFeedbackResult == '2',
              expand: false,
              onPressed: _submittingFeedback
                  ? null
                  : () => setState(
                      () => _selectedFeedbackResult =
                          _selectedFeedbackResult == '2' ? null : '2',
                    ),
            ),
            ThudoFilterPill(
              key: const ValueKey('news-ai-feedback-3'),
              label: '较差',
              selected: _selectedFeedbackResult == '3',
              expand: false,
              onPressed: _submittingFeedback
                  ? null
                  : () => setState(
                      () => _selectedFeedbackResult =
                          _selectedFeedbackResult == '3' ? null : '3',
                    ),
            ),
          ],
        ),
        if (_selectedFeedbackResult != null) ...[
          const SizedBox(height: 8),
          Row(
            children: [
              Expanded(
                child: ThudoTextField(
                  key: const ValueKey('news-ai-feedback-suggestion-field'),
                  controller: _feedbackSuggestionCtrl,
                  hint: '补充翻译建议（可选）',
                ),
              ),
              const SizedBox(width: 8),
              _foruiButton(
                context,
                key: const ValueKey('news-ai-feedback-submit'),
                variant: FButtonVariant.secondary,
                onPress: _submittingFeedback
                    ? null
                    : () => unawaited(_submitAiTranslateFeedback()),
                prefix: _submittingFeedback
                    ? const ThudoActivityIndicator(size: 14)
                    : const Icon(Icons.send_rounded, size: 14),
                child: const Text('提交'),
              ),
            ],
          ),
        ],
      ],
    );
  }
}

class _TodayOfficeNoticesDialog extends StatelessWidget {
  const _TodayOfficeNoticesDialog({required this.notices});

  final List<info_sdk.InfoNewsTodayOfficeNotice> notices;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final tokens = ThudoThemeExtension.of(context);
    return ServiceFeatureFrame(
      title: Text('今日办公通知（${notices.length}）'),
      actions: const [ServiceCloseButton()],
      content: Builder(
        builder: (dialogContext) {
          final viewport = MediaQuery.sizeOf(dialogContext);
          final dialogWidth = (viewport.width * 0.84).clamp(320.0, 720.0);
          final dialogHeight = (viewport.height * 0.68).clamp(300.0, 620.0);
          return SizedBox(
            width: dialogWidth,
            height: dialogHeight,
            child: notices.isEmpty
                ? const Center(
                    child: ThudoEmptyStateCard(
                      icon: Icons.campaign_outlined,
                      title: '今日暂无办公通知',
                      subtitle: '当前没有新的今日办公通知。',
                      compact: true,
                    ),
                  )
                : ListView.separated(
                    key: const ValueKey('news-today-office-notices-list'),
                    itemCount: notices.length,
                    separatorBuilder: (_, _) => const SizedBox(height: 8),
                    itemBuilder: (context, index) {
                      final notice = notices[index];
                      final rawUrl = notice.url?.trim() ?? '';
                      final targetUrl = rawUrl.isNotEmpty
                          ? _normalizeInfoUrl(rawUrl)
                          : (notice.id.trim().isNotEmpty
                                ? _infoNewsDetailUrl(notice.id.trim())
                                : '');
                      final isPdf =
                          targetUrl.isNotEmpty && _isPdfUrl(targetUrl);
                      final isExternal =
                          rawUrl.isNotEmpty &&
                          !rawUrl.contains('xnzx_fg/detail');
                      return overview.ThudoSurface(
                        key: ValueKey('news-today-office-notice-$index'),
                        tone: overview.ThudoSurfaceTone.raised,
                        leadingAccentColor: notice.isTop
                            ? tokens.warning
                            : scheme.primary,
                        padding: const EdgeInsets.fromLTRB(14, 11, 10, 11),
                        onTap: targetUrl.isEmpty
                            ? null
                            : () => unawaited(
                                _openNewsExternalUrl(
                                  context,
                                  title: notice.title.isEmpty
                                      ? '今日办公通知'
                                      : notice.title,
                                  url: targetUrl,
                                  subtitle: isPdf
                                      ? '今日办公通知 · PDF 简报'
                                      : '今日办公通知',
                                ),
                              ),
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.center,
                          children: [
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    notice.title.isEmpty
                                        ? '未命名办公通知'
                                        : notice.title,
                                    style: theme.textTheme.titleSmall?.copyWith(
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                  const SizedBox(height: 6),
                                  Wrap(
                                    spacing: 6,
                                    runSpacing: 4,
                                    crossAxisAlignment:
                                        WrapCrossAlignment.center,
                                    children: [
                                      if (notice.isTop)
                                        const ThudoStatusPill(
                                          icon: Icons.push_pin_outlined,
                                          label: '置顶',
                                          tone: ThudoStatusTone.warning,
                                          compact: true,
                                        ),
                                      if (notice.departmentName
                                              ?.trim()
                                              .isNotEmpty ==
                                          true)
                                        ThudoStatusPill(
                                          icon: Icons.apartment_rounded,
                                          label: notice.departmentName!.trim(),
                                          tone: ThudoStatusTone.neutral,
                                          compact: true,
                                        ),
                                      if (isPdf)
                                        const ThudoStatusPill(
                                          icon: Icons.picture_as_pdf_outlined,
                                          label: 'PDF 简报',
                                          tone: ThudoStatusTone.warning,
                                          compact: true,
                                        )
                                      else if (isExternal)
                                        const ThudoStatusPill(
                                          icon: Icons.open_in_new_rounded,
                                          label: '外链',
                                          tone: ThudoStatusTone.info,
                                          compact: true,
                                        ),
                                      if (notice.publishedAt
                                              ?.trim()
                                              .isNotEmpty ==
                                          true)
                                        Text(
                                          notice.publishedAt!.trim(),
                                          style: theme.textTheme.labelSmall
                                              ?.copyWith(
                                                color: scheme.onSurfaceVariant,
                                                fontFeatures: const [
                                                  FontFeature.tabularFigures(),
                                                ],
                                              ),
                                        ),
                                    ],
                                  ),
                                ],
                              ),
                            ),
                            if (targetUrl.isNotEmpty) ...[
                              const SizedBox(width: 6),
                              Icon(
                                isPdf
                                    ? Icons.picture_as_pdf_outlined
                                    : Icons.open_in_new_rounded,
                                size: 17,
                                color: scheme.primary,
                              ),
                            ],
                          ],
                        ),
                      );
                    },
                  ),
          );
        },
      ),
    );
  }
}

class _AddSubscriptionDialog extends ConsumerStatefulWidget {
  const _AddSubscriptionDialog({required this.catalog});

  final sdk.NewsCatalog catalog;

  @override
  ConsumerState<_AddSubscriptionDialog> createState() =>
      _AddSubscriptionDialogState();
}

class _AddSubscriptionDialogState
    extends ConsumerState<_AddSubscriptionDialog> {
  sdk.NewsChannel? _channel;
  sdk.NewsSource? _source;
  final TextEditingController _keywordCtrl = TextEditingController();

  final Map<String, String> _columnIdByTitle = <String, String>{};
  final Map<String, String> _deptIdByName = <String, String>{};
  Set<String>? _linkedSourceNames;
  Set<String>? _linkedChannelTitles;
  bool _loadingLinkedSources = false;
  bool _loadingLinkedChannels = false;
  int _channelLinkGen = 0;
  int _sourceLinkGen = 0;

  @override
  void initState() {
    super.initState();
    unawaited(Future<void>.microtask(_primeBidirectionalIndexes));
  }

  @override
  void dispose() {
    _keywordCtrl.dispose();
    super.dispose();
  }

  Future<void> _primeBidirectionalIndexes() async {
    // Seed lookup tables from already-loaded filter dictionaries (best-effort).
    try {
      final subcats = await ref.read(
        infoNewsSubcategoriesProvider('all').future,
      );
      for (final row in subcats) {
        final id = _pickMapText(row, const ['lmid', 'id', 'code']);
        final name = _pickMapText(row, const ['lmmc', 'name', 'mc', 'label']);
        if (id.isNotEmpty && name.isNotEmpty) {
          _columnIdByTitle[name] = id;
        }
      }
    } on Object {
      // Best-effort index seeding.
    }
    try {
      final depts = await ref.read(infoNewsDepartmentsProvider('all').future);
      for (final row in depts) {
        final id = _pickMapText(row, const ['dwh', 'id', 'code']);
        final name = _pickMapText(row, const ['dwmc', 'name', 'mc', 'label']);
        if (id.isNotEmpty && name.isNotEmpty) {
          _deptIdByName[name] = id;
        }
      }
    } on Object {
      // Best-effort index seeding.
    }
    try {
      final client = await ref.read(thuKitClientProvider.future);
      final channels = await client.infoPortal.studentNewsChannels();
      for (final ch in channels) {
        final id = ch.id.trim();
        final name = ch.name.trim();
        if (id.isNotEmpty && name.isNotEmpty) {
          _columnIdByTitle.putIfAbsent(name, () => id);
        }
      }
      final directory = await client.infoPortal.departmentDirectory();
      for (final unit in directory) {
        final id = (unit.departmentCode?.trim().isNotEmpty == true
                ? unit.departmentCode!
                : unit.code)
            .trim();
        final name = unit.name.trim();
        if (id.isNotEmpty && name.isNotEmpty) {
          _deptIdByName.putIfAbsent(name, () => id);
        }
      }
    } on Object {
      // Best-effort index seeding; silent fallback keeps full catalog usable.
    }
  }

  Future<void> _onChannelChanged(sdk.NewsChannel? next) async {
    final gen = ++_channelLinkGen;
    setState(() {
      _channel = next;
      if (next == null) {
        _linkedSourceNames = null;
        _loadingLinkedSources = false;
      }
    });
    if (next == null) return;
    final lmid = _columnIdByTitle[next.title.trim()];
    if (lmid == null || lmid.isEmpty) return;
    setState(() => _loadingLinkedSources = true);
    try {
      final client = await ref.read(thuKitClientProvider.future);
      final options = await ThuKitFailure.guard(
        () => client.infoPortal.subscribeDepartmentsByColumn(lmid),
      );
      if (!mounted || gen != _channelLinkGen) return;
      final allowedNames = <String>{};
      for (final opt in options) {
        final name = opt.name.trim();
        final id = opt.id.trim();
        if (name.isNotEmpty) {
          allowedNames.add(name);
          if (id.isNotEmpty) {
            _deptIdByName[name] = id;
          }
        }
      }
      final matched = widget.catalog.sources
          .where((s) => allowedNames.contains(s.name.trim()))
          .toList(growable: false);
      setState(() {
        _loadingLinkedSources = false;
        _linkedSourceNames = matched.isNotEmpty ? allowedNames : null;
        if (_source != null &&
            _linkedSourceNames != null &&
            !_linkedSourceNames!.contains(_source!.name.trim())) {
          _source = null;
        }
      });
    } on Object {
      if (!mounted || gen != _channelLinkGen) return;
      setState(() {
        _loadingLinkedSources = false;
        _linkedSourceNames = null;
      });
    }
  }

  Future<void> _onSourceChanged(sdk.NewsSource? next) async {
    final gen = ++_sourceLinkGen;
    setState(() {
      _source = next;
      if (next == null) {
        _linkedChannelTitles = null;
        _loadingLinkedChannels = false;
      }
    });
    if (next == null) return;
    final dwh = _deptIdByName[next.name.trim()];
    if (dwh == null || dwh.isEmpty) return;
    setState(() => _loadingLinkedChannels = true);
    try {
      final client = await ref.read(thuKitClientProvider.future);
      final columns = await ThuKitFailure.guard(
        () => client.infoPortal.subscribeColumnsByDepartment(dwh),
      );
      if (!mounted || gen != _sourceLinkGen) return;
      final allowedTitles = <String>{};
      for (final col in columns) {
        final name = col.name.trim();
        final id = col.id.trim();
        if (name.isNotEmpty) {
          allowedTitles.add(name);
          if (id.isNotEmpty) {
            _columnIdByTitle[name] = id;
          }
        }
      }
      final matched = widget.catalog.channels
          .where((c) => allowedTitles.contains(c.title.trim()))
          .toList(growable: false);
      setState(() {
        _loadingLinkedChannels = false;
        _linkedChannelTitles = matched.isNotEmpty ? allowedTitles : null;
        if (_channel != null &&
            _linkedChannelTitles != null &&
            !_linkedChannelTitles!.contains(_channel!.title.trim())) {
          _channel = null;
        }
      });
    } on Object {
      if (!mounted || gen != _sourceLinkGen) return;
      setState(() {
        _loadingLinkedChannels = false;
        _linkedChannelTitles = null;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final keyword = _keywordCtrl.text.trim();
    final canSubmit =
        _channel != null || _source != null || keyword.isNotEmpty;
    final visibleChannels = _linkedChannelTitles == null
        ? widget.catalog.channels
        : widget.catalog.channels
              .where((c) => _linkedChannelTitles!.contains(c.title.trim()))
              .toList(growable: false);
    final visibleSources = _linkedSourceNames == null
        ? widget.catalog.sources
        : widget.catalog.sources
              .where((s) => _linkedSourceNames!.contains(s.name.trim()))
              .toList(growable: false);
    final safeChannel = visibleChannels.contains(_channel) ? _channel : null;
    final safeSource = visibleSources.contains(_source) ? _source : null;

    return AlertDialog(
      title: Row(
        children: [
          Container(
            width: 34,
            height: 34,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: scheme.primary.withValues(alpha: 0.12),
              borderRadius: BorderRadius.circular(10),
              border: Border.all(
                color: scheme.primary.withValues(alpha: 0.22),
                width: 0.85,
              ),
            ),
            child: Icon(
              Icons.notifications_active_outlined,
              size: 18,
              color: scheme.primary,
            ),
          ),
          const SizedBox(width: 10),
          const Expanded(child: Text('添加订阅规则')),
        ],
      ),
      content: SizedBox(
        width: 440,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            overview.ThudoSurface(
              tone: overview.ThudoSurfaceTone.subtle,
              leadingAccentColor: scheme.primary,
              padding: const EdgeInsets.fromLTRB(16, 14, 14, 14),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (widget.catalog.channels.isNotEmpty) ...[
                    DropdownButtonFormField<sdk.NewsChannel?>(
                      key: ValueKey(
                        'news-sub-channel-${safeChannel?.title ?? 'none'}-${visibleChannels.length}',
                      ),
                      initialValue: safeChannel,
                      decoration: InputDecoration(
                        labelText: _linkedChannelTitles != null
                            ? '选择栏目（已按单位联动筛选 ${visibleChannels.length} 项）'
                            : '选择栏目（可选）',
                        suffixIcon: _loadingLinkedChannels
                            ? const Padding(
                                padding: EdgeInsets.all(12),
                                child: ThudoActivityIndicator(size: 14),
                              )
                            : null,
                      ),
                      items: [
                        const DropdownMenuItem<sdk.NewsChannel?>(
                          value: null,
                          child: Text('不限栏目'),
                        ),
                        ...visibleChannels.map(
                          (c) => DropdownMenuItem<sdk.NewsChannel?>(
                            value: c,
                            child: Text(c.title),
                          ),
                        ),
                      ],
                      onChanged: (v) => unawaited(_onChannelChanged(v)),
                    ),
                    const SizedBox(height: 12),
                  ],
                  if (widget.catalog.sources.isNotEmpty) ...[
                    DropdownButtonFormField<sdk.NewsSource?>(
                      key: ValueKey(
                        'news-sub-source-${safeSource?.name ?? 'none'}-${visibleSources.length}',
                      ),
                      initialValue: safeSource,
                      decoration: InputDecoration(
                        labelText: _linkedSourceNames != null
                            ? '选择发布单位（已按栏目联动筛选 ${visibleSources.length} 项）'
                            : '选择发布单位（可选）',
                        suffixIcon: _loadingLinkedSources
                            ? const Padding(
                                padding: EdgeInsets.all(12),
                                child: ThudoActivityIndicator(size: 14),
                              )
                            : null,
                      ),
                      items: [
                        const DropdownMenuItem<sdk.NewsSource?>(
                          value: null,
                          child: Text('不限发布单位'),
                        ),
                        ...visibleSources.map(
                          (s) => DropdownMenuItem<sdk.NewsSource?>(
                            value: s,
                            child: Text(s.name),
                          ),
                        ),
                      ],
                      onChanged: (v) => unawaited(_onSourceChanged(v)),
                    ),
                    const SizedBox(height: 12),
                  ],
                  ThudoTextField(
                    key: const ValueKey('news-subscription-keyword-field'),
                    controller: _keywordCtrl,
                    onChanged: (_) => setState(() {}),
                    label: const Text('关键词（可选）'),
                  ),
                ],
              ),
            ),
            if (canSubmit) ...[
              const SizedBox(height: 12),
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: [
                  if (safeChannel != null)
                    ThudoStatusPill(
                      icon: Icons.tag_rounded,
                      label: '栏目：${safeChannel.title}',
                      tone: ThudoStatusTone.primary,
                      compact: true,
                    ),
                  if (safeSource != null)
                    ThudoStatusPill(
                      icon: Icons.apartment_rounded,
                      label: '发布单位：${safeSource.name}',
                      tone: ThudoStatusTone.info,
                      compact: true,
                    ),
                  if (keyword.isNotEmpty)
                    ThudoStatusPill(
                      icon: Icons.search_rounded,
                      label: '关键词：$keyword',
                      tone: ThudoStatusTone.warning,
                      compact: true,
                    ),
                ],
              ),
            ],
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('取消'),
        ),
        TextButton(
          key: const ValueKey('news-subscription-submit-button'),
          onPressed: canSubmit
              ? () => Navigator.of(context).pop((
                  channel: safeChannel,
                  source: safeSource,
                  keyword: keyword,
                ))
              : null,
          child: const Text('保存订阅'),
        ),
      ],
    );
  }
}

class _ErrorRetry extends StatelessWidget {
  const _ErrorRetry({required this.message, required this.onRetry});

  final String message;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: ThudoErrorStateCard(
        title: message,
        actionLabel: '重试',
        onAction: onRetry,
        compact: true,
      ),
    );
  }
}

({int? year, int month, int day})? _parseNewsDate(String raw) {
  final trimmed = raw.trim();
  if (trimmed.isEmpty) return null;
  final full = RegExp(r'(\d{4})[-/.](\d{1,2})[-/.](\d{1,2})').firstMatch(
    trimmed,
  );
  if (full != null) {
    final year = int.tryParse(full.group(1)!);
    final month = int.tryParse(full.group(2)!);
    final day = int.tryParse(full.group(3)!);
    if (month != null &&
        day != null &&
        month >= 1 &&
        month <= 12 &&
        day >= 1 &&
        day <= 31) {
      return (year: year, month: month, day: day);
    }
  }
  final short = RegExp(r'(?<!\d)(\d{1,2})[-/.](\d{1,2})(?!\d)').firstMatch(
    trimmed,
  );
  if (short != null) {
    final month = int.tryParse(short.group(1)!);
    final day = int.tryParse(short.group(2)!);
    if (month != null &&
        day != null &&
        month >= 1 &&
        month <= 12 &&
        day >= 1 &&
        day <= 31) {
      return (year: null, month: month, day: day);
    }
  }
  return null;
}

bool _isRecentNewsDate(
  String raw,
  ({int? year, int month, int day})? parsed,
) {
  final trimmed = raw.trim();
  if (trimmed.contains('今天') ||
      trimmed.contains('刚刚') ||
      trimmed.contains('小时前') ||
      trimmed.contains('分钟前')) {
    return true;
  }
  if (parsed == null) return false;
  final now = DateTime.now();
  final target = DateTime(parsed.year ?? now.year, parsed.month, parsed.day);
  final today = DateTime(now.year, now.month, now.day);
  final diffDays = today.difference(target).inDays;
  return diffDays >= 0 && diffDays <= 3;
}

ThudoStatusTone _newsChannelTone(String label) {
  final trimmed = label.trim();
  if (trimmed.isEmpty) return ThudoStatusTone.primary;
  const tones = <ThudoStatusTone>[
    ThudoStatusTone.primary,
    ThudoStatusTone.info,
    ThudoStatusTone.success,
    ThudoStatusTone.warning,
  ];
  return tones[trimmed.hashCode.abs() % tones.length];
}

Color _newsChannelAccentColor(BuildContext context, String label) {
  final scheme = Theme.of(context).colorScheme;
  final tokens = ThudoThemeExtension.of(context);
  return switch (_newsChannelTone(label)) {
    ThudoStatusTone.primary => scheme.primary,
    ThudoStatusTone.info => tokens.info,
    ThudoStatusTone.success => tokens.success,
    ThudoStatusTone.warning => tokens.warning,
    ThudoStatusTone.danger => tokens.danger,
    ThudoStatusTone.neutral => scheme.onSurfaceVariant,
  };
}

Widget _foruiButton(
  BuildContext context, {
  Key? key,
  required FButtonVariant variant,
  required VoidCallback? onPress,
  Widget? prefix,
  required Widget child,
}) {
  final button = FButton(
    key: key,
    variant: variant,
    size: FButtonSizeVariant.sm,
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

List<String> _splitNewsParagraphs(String raw) {
  final normalized = raw.replaceAll('\r\n', '\n').replaceAll('\r', '\n').trim();
  if (normalized.isEmpty) return const <String>[''];
  final parts = normalized
      .split(RegExp(r'\n\s*\n|\n'))
      .map((p) => p.trim())
      .where((p) => p.isNotEmpty)
      .toList(growable: false);
  return parts.isEmpty ? <String>[normalized] : parts;
}


String _pickMapText(Map<String, dynamic> map, List<String> keys) {
  for (final key in keys) {
    final value = map[key];
    if (value is String && value.trim().isNotEmpty) {
      return value.trim();
    }
  }
  return '';
}

String _normalizeInfoUrl(String raw) {
  final trimmed = raw.trim();
  if (trimmed.isEmpty) return '';
  if (trimmed.startsWith('http://') || trimmed.startsWith('https://')) {
    return trimmed;
  }
  if (trimmed.startsWith('//')) {
    return 'https:$trimmed';
  }
  if (trimmed.startsWith('/')) {
    return 'https://info.tsinghua.edu.cn$trimmed';
  }
  return '';
}

bool _isPdfUrl(String url) {
  final lower = url.toLowerCase();
  return lower.endsWith('.pdf') ||
      lower.contains('.pdf?') ||
      lower.contains('.pdf#') ||
      lower.contains('filetype=pdf');
}

String _infoNewsDetailUrl(String xxid) =>
    'https://info.tsinghua.edu.cn/f/info/xnzx_fg/detail'
    '?xxid=${Uri.encodeQueryComponent(xxid)}';

Future<void> _openNewsExternalUrl(
  BuildContext context, {
  required String title,
  required String url,
  String? subtitle,
}) {
  final normalized = _normalizeInfoUrl(url);
  if (normalized.isEmpty) return Future<void>.value();
  return openAuthenticatedWebView(
    context,
    title: title,
    url: normalized,
    subtitle:
        subtitle ?? (_isPdfUrl(normalized) ? 'PDF 简报预览' : '信息门户外部链接'),
  );
}

String _extractTranslationField(
  Map<String, dynamic> map,
  List<String> keys,
) {
  final direct = _pickMapText(map, keys);
  if (direct.isNotEmpty) return direct;
  final nested = map['data'];
  if (nested is Map<String, dynamic>) {
    return _pickMapText(nested, keys);
  }
  return '';
}

List<Map<String, dynamic>> _extractRecentNewsItems(
  Map<String, dynamic> payload,
) {
  dynamic raw =
      payload['list'] ??
      payload['rows'] ??
      payload['records'] ??
      payload['items'] ??
      payload['data'];
  if (raw is Map<String, dynamic>) {
    raw =
        raw['list'] ??
        raw['rows'] ??
        raw['records'] ??
        raw['items'];
  }
  if (raw is List) {
    return raw.whereType<Map<String, dynamic>>().toList(growable: false);
  }
  return const <Map<String, dynamic>>[];
}

class _InfoMediaPreview {
  const _InfoMediaPreview({
    required this.imageUrl,
    required this.isVideo,
    required this.badgeLabel,
  });

  final String imageUrl;
  final bool isVideo;
  final String badgeLabel;
}

@visibleForTesting
({String title, String body}) extractNewsTranslationFields(
  Map<String, dynamic> payload,
) {
  final title = _extractTranslationField(payload, const [
    'title',
    'translatedTitle',
    'enTitle',
    'bt',
  ]);
  final body = _extractTranslationField(payload, const [
    'content_text',
    'content_html',
    'content',
    'translatedContent',
    'enContent',
    'translation',
    'text',
    'nr',
  ]);
  return (title: title, body: body);
}

@visibleForTesting
({String title, String subtitle, String linkUrl, String imageUrl})
parseNewsBannerItemJson(Map<String, dynamic> item) {
  final title = _pickMapText(item, const ['title', 'bt', 'name', 'mc']);
  final subtitle = _pickMapText(item, const ['dwmc', 'source', 'lmmc', 'fbsj']);
  final linkUrl = _normalizeInfoUrl(
    _pickMapText(item, const [
      'link_url',
      'externalUrl',
      'external_url',
      'zxurl',
      'url',
      'linkUrl',
      'href',
    ]),
  );
  final imageUrl = _normalizeInfoUrl(
    _pickMapText(item, const [
      'image_url',
      'imageUrl',
      'cover_url',
      'coverUrl',
      'picUrl',
      'imgUrl',
    ]),
  );
  return (
    title: title,
    subtitle: subtitle,
    linkUrl: linkUrl,
    imageUrl: imageUrl,
  );
}

@visibleForTesting
({
  String title,
  String department,
  String publishedAt,
  String channel,
  String externalUrl,
})
parseRecentNewsItemJson(Map<String, dynamic> item) {
  final title = _pickMapText(item, const ['title', 'bt', 'xxbt', 'name']);
  final department = _pickMapText(item, const ['source', 'dwmc', 'fbdw']);
  final publishedAt = _pickMapText(item, const [
    'published_at',
    'fbsj',
    'publishedAt',
    'time',
    'date',
  ]);
  final channel = _pickMapText(item, const [
    'category_name',
    'lmmc',
    'channel',
    'type',
  ]);
  final externalUrl = _normalizeInfoUrl(
    _pickMapText(item, const [
      'externalUrl',
      'external_url',
      'link',
      'link_url',
      'zxurl',
      'url',
      'linkUrl',
      'href',
    ]),
  );
  return (
    title: title,
    department: department,
    publishedAt: publishedAt,
    channel: channel,
    externalUrl: externalUrl,
  );
}

@visibleForTesting
({String imageUrl, bool isVideo, String badgeLabel})? extractInfoMediaPreview(
  Map<String, dynamic>? row,
) {
  final preview = _extractInfoMediaPreview(row);
  if (preview == null) return null;
  return (
    imageUrl: preview.imageUrl,
    isVideo: preview.isVideo,
    badgeLabel: preview.badgeLabel,
  );
}

_InfoMediaPreview? _extractInfoMediaPreview(Map<String, dynamic>? row) {
  if (row == null || row.isEmpty) return null;
  String pickUrl(Map<String, dynamic> map, List<String> keys) {
    for (final k in keys) {
      final v = map[k];
      if (v is String && v.trim().isNotEmpty) return v.trim();
    }
    return '';
  }

  var imageUrl = pickUrl(row, const [
    'cover_url',
    'coverUrl',
    'image_url',
    'pic_url',
    'picUrl',
    'imgUrl',
    'imageUrl',
    'thumb_url',
    'thumbUrl',
    'tpUrl',
    'tp',
    'url',
    'file_url',
    'fileUrl',
    'media_url',
    'mediaUrl',
    'src',
  ]);
  final videoUrl = pickUrl(row, const [
    'video_url',
    'videoUrl',
    'spUrl',
    'play_url',
    'playUrl',
  ]);
  final typeText =
      '${row['media_type'] ?? row['mediaType'] ?? row['type'] ?? row['lx'] ?? ''}'
          .toLowerCase();
  final isVideo =
      videoUrl.isNotEmpty ||
      typeText.contains('video') ||
      typeText.contains('mp4') ||
      typeText.contains('视频');

  var count = 0;
  for (final listKey in const ['images', 'pics', 'media', 'files', 'list']) {
    final nested = row[listKey];
    if (nested is List && nested.isNotEmpty) {
      count = nested.length;
      if (imageUrl.isEmpty) {
        final first = nested.first;
        if (first is String && first.trim().isNotEmpty) {
          imageUrl = first.trim();
        } else if (first is Map) {
          imageUrl = pickUrl(Map<String, dynamic>.from(first), const [
            'cover_url',
            'coverUrl',
            'image_url',
            'picUrl',
            'imgUrl',
            'imageUrl',
            'thumbUrl',
            'url',
            'fileUrl',
          ]);
        }
      }
      break;
    }
  }

  if (imageUrl.isEmpty && !isVideo && count == 0) {
    return null;
  }
  final badgeLabel = isVideo
      ? '含视频'
      : (count > 1 ? '$count 张图' : '含图片');
  return _InfoMediaPreview(
    imageUrl: imageUrl,
    isVideo: isVideo,
    badgeLabel: badgeLabel,
  );
}

class _InfoMediaThumbnail extends StatelessWidget {
  const _InfoMediaThumbnail({
    super.key,
    required this.imageUrl,
    required this.isVideo,
    required this.badgeLabel,
  });

  final String imageUrl;
  final bool isVideo;
  final String badgeLabel;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return ClipRRect(
      borderRadius: BorderRadius.circular(8),
      child: SizedBox(
        width: 68,
        height: 48,
        child: Stack(
          fit: StackFit.expand,
          children: [
            Image.network(
              imageUrl,
              fit: BoxFit.cover,
              frameBuilder: thudoImageFrameBuilder(),
              errorBuilder: (_, _, _) => DecoratedBox(
                decoration: BoxDecoration(
                  color: scheme.surfaceContainerHighest.withValues(alpha: 0.7),
                ),
                child: Center(
                  child: Icon(
                    isVideo
                        ? Icons.play_circle_outline_rounded
                        : Icons.image_outlined,
                    size: 18,
                    color: scheme.onSurfaceVariant,
                  ),
                ),
              ),
            ),
            if (isVideo)
              Align(
                alignment: Alignment.bottomRight,
                child: Container(
                  margin: const EdgeInsets.all(3),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 4,
                    vertical: 1,
                  ),
                  decoration: BoxDecoration(
                    color: Colors.black.withValues(alpha: 0.65),
                    borderRadius: BorderRadius.circular(4),
                  ),
                  child: const Icon(
                    Icons.play_arrow_rounded,
                    size: 12,
                    color: Colors.white,
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _NewsDetailMediaStrip extends StatelessWidget {
  const _NewsDetailMediaStrip({super.key, required this.mediaItems});

  final List<Map<String, dynamic>> mediaItems;

  @override
  Widget build(BuildContext context) {
    final previews = mediaItems
        .map(_extractInfoMediaPreview)
        .whereType<_InfoMediaPreview>()
        .toList(growable: false);
    if (previews.isEmpty) return const SizedBox.shrink();
    return overview.ThudoSurface(
      tone: overview.ThudoSurfaceTone.subtle,
      padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
      child: Wrap(
        spacing: 8,
        runSpacing: 8,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          for (final preview in previews)
            if (preview.imageUrl.isNotEmpty)
              _InfoMediaThumbnail(
                imageUrl: preview.imageUrl,
                isVideo: preview.isVideo,
                badgeLabel: preview.badgeLabel,
              )
            else
              ThudoStatusPill(
                icon: preview.isVideo
                    ? Icons.play_circle_outline_rounded
                    : Icons.image_outlined,
                label: preview.badgeLabel,
                tone: ThudoStatusTone.info,
                compact: true,
              ),
        ],
      ),
    );
  }
}
