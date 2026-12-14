import 'dart:async';
import 'dart:io';

import 'package:file_selector/file_selector.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:forui/forui.dart';
import 'package:material_ui/material_ui.dart';
import 'package:thukit/news.dart' as sdk;
import 'package:thukit/read.dart' as provenance;

import '../../core/core.dart';
import '../../state/thukit_info_portal_controller.dart';
import '../../state/thukit_news_controller.dart';
import '../overview/widgets/overview_components.dart' as overview;
import '../services/widgets/service_feature_frame.dart';

enum _NewsTab { feed, recent, favorites, subscriptions }

/// INFO news list, favorites, subscriptions, and article detail page backed by
/// `package:thukit/news.dart` and `package:thukit/info_portal.dart`.
class ThuKitNewsPage extends ConsumerStatefulWidget {
  const ThuKitNewsPage({
    super.key,
    this.savePathPicker,
    this.articleIdResolver,
    this.attachmentFileIdResolver,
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
        onToggleFavorite: () => _toggleFavorite(article),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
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
                    final title = _pickMapText(item, const [
                      'bt',
                      'title',
                      'name',
                      'mc',
                    ]);
                    final subtitle = _pickMapText(item, const [
                      'dwmc',
                      'source',
                      'lmmc',
                      'fbsj',
                    ]);
                    final scheme = Theme.of(context).colorScheme;
                    return ConstrainedBox(
                      constraints: const BoxConstraints(
                        minWidth: 220,
                        maxWidth: 320,
                      ),
                      child: overview.ThudoSurface(
                        tone: overview.ThudoSurfaceTone.subtle,
                        leadingAccentColor: scheme.primary,
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 10,
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Text(
                              title.isEmpty ? '门户横幅公告' : title,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: Theme.of(context).textTheme.titleSmall
                                  ?.copyWith(fontWeight: FontWeight.w600),
                            ),
                            if (subtitle.isNotEmpty) ...[
                              const SizedBox(height: 2),
                              Text(
                                subtitle,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: Theme.of(context).textTheme.bodySmall
                                    ?.copyWith(color: scheme.onSurfaceVariant),
                              ),
                            ],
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
                      final title = _pickMapText(item, const [
                        'bt',
                        'title',
                        'xxbt',
                        'name',
                      ]);
                      final dept = _pickMapText(item, const [
                        'dwmc',
                        'source',
                        'fbdw',
                      ]);
                      final time = _pickMapText(item, const [
                        'fbsj',
                        'publishedAt',
                        'time',
                        'date',
                      ]);
                      final channel = _pickMapText(item, const [
                        'lmmc',
                        'channel',
                        'type',
                      ]);
                      final scheme = Theme.of(context).colorScheme;
                      return overview.ThudoSurface(
                        tone: overview.ThudoSurfaceTone.raised,
                        padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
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
/// like toggle (`setNewsLike`), favorite toggle, and native attachment
/// downloads (`downloadNewsAttachment`).
class ThuKitNewsDetailDialog extends ConsumerStatefulWidget {
  const ThuKitNewsDetailDialog({
    super.key,
    required this.article,
    this.xxid,
    this.savePathPicker,
    this.articleIdResolver,
    this.attachmentFileIdResolver,
    this.onToggleFavorite,
  });

  final sdk.NewsArticle article;
  final String? xxid;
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
  bool _loading = true;
  String? _error;
  bool _favorited = false;
  bool? _liked;
  bool _togglingLike = false;
  String? _resolvedXxid;
  bool _translating = false;
  Map<String, dynamic>? _aiTranslation;
  String? _aiTranslateError;
  List<Map<String, dynamic>> _mediaItems = const <Map<String, dynamic>>[];
  final Set<int> _downloadingAttachments = <int>{};

  @override
  void initState() {
    super.initState();
    _favorited = widget.article.favorited;
    _resolvedXxid = widget.xxid;
    unawaited(Future<void>.microtask(_load));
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
      }
    } on Object catch (error) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = newsFailureMessage(error);
      });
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
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final tokens = ThudoThemeExtension.of(context);
    final channel = widget.article.channel.trim();
    final source = widget.article.source.trim();
    final publishedAt = widget.article.publishedAt.trim();
    final channelTone = _newsChannelTone(channel);
    final accentColor = _favorited
        ? tokens.warning
        : _newsChannelAccentColor(context, channel.isNotEmpty ? channel : source);
    final hasMeta =
        channel.isNotEmpty ||
        source.isNotEmpty ||
        publishedAt.isNotEmpty ||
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
                        child: Wrap(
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
                                    style: theme.textTheme.labelSmall?.copyWith(
                                      color: scheme.onSurfaceVariant,
                                      fontFeatures: const [
                                        FontFeature.tabularFigures(),
                                      ],
                                    ),
                                  ),
                                ],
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
                                    final translatedTitle =
                                        _extractTranslationField(
                                          _aiTranslation!,
                                          const [
                                            'title',
                                            'translatedTitle',
                                            'enTitle',
                                            'bt',
                                          ],
                                        );
                                    final translatedBody =
                                        _extractTranslationField(
                                          _aiTranslation!,
                                          const [
                                            'content',
                                            'translatedContent',
                                            'enContent',
                                            'translation',
                                            'text',
                                            'nr',
                                          ],
                                        );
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
                  ],
                ),
              ),
          );
        },
      ),
    );
  }
}

class _AddSubscriptionDialog extends StatefulWidget {
  const _AddSubscriptionDialog({required this.catalog});

  final sdk.NewsCatalog catalog;

  @override
  State<_AddSubscriptionDialog> createState() => _AddSubscriptionDialogState();
}

class _AddSubscriptionDialogState extends State<_AddSubscriptionDialog> {
  sdk.NewsChannel? _channel;
  sdk.NewsSource? _source;
  final TextEditingController _keywordCtrl = TextEditingController();

  @override
  void dispose() {
    _keywordCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final keyword = _keywordCtrl.text.trim();
    final canSubmit =
        _channel != null || _source != null || keyword.isNotEmpty;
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
                    DropdownButtonFormField<sdk.NewsChannel>(
                      initialValue: _channel,
                      decoration: const InputDecoration(labelText: '选择栏目（可选）'),
                      items: widget.catalog.channels
                          .map(
                            (c) =>
                                DropdownMenuItem(value: c, child: Text(c.title)),
                          )
                          .toList(growable: false),
                      onChanged: (v) => setState(() => _channel = v),
                    ),
                    const SizedBox(height: 12),
                  ],
                  if (widget.catalog.sources.isNotEmpty) ...[
                    DropdownButtonFormField<sdk.NewsSource>(
                      initialValue: _source,
                      decoration: const InputDecoration(
                        labelText: '选择发布单位（可选）',
                      ),
                      items: widget.catalog.sources
                          .map(
                            (s) =>
                                DropdownMenuItem(value: s, child: Text(s.name)),
                          )
                          .toList(growable: false),
                      onChanged: (v) => setState(() => _source = v),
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
                  if (_channel != null)
                    ThudoStatusPill(
                      icon: Icons.tag_rounded,
                      label: '栏目：${_channel!.title}',
                      tone: ThudoStatusTone.primary,
                      compact: true,
                    ),
                  if (_source != null)
                    ThudoStatusPill(
                      icon: Icons.apartment_rounded,
                      label: '发布单位：${_source!.name}',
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
                  channel: _channel,
                  source: _source,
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
    'coverUrl',
    'picUrl',
    'imgUrl',
    'imageUrl',
    'thumbUrl',
    'tpUrl',
    'tp',
    'url',
    'fileUrl',
    'mediaUrl',
    'src',
  ]);
  final videoUrl = pickUrl(row, const ['videoUrl', 'spUrl', 'playUrl']);
  final typeText =
      '${row['mediaType'] ?? row['type'] ?? row['lx'] ?? ''}'.toLowerCase();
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
            'coverUrl',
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
