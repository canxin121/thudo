import 'dart:async';
import 'dart:io';

import 'package:file_selector/file_selector.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:forui/forui.dart';
import 'package:material_ui/material_ui.dart';
import 'package:thukit/news.dart' as sdk;
import 'package:thukit/read.dart' as provenance;

import '../../core/core.dart';
import '../../state/thukit_news_controller.dart';
import '../services/widgets/service_feature_frame.dart';

enum _NewsTab { feed, favorites, subscriptions }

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
  final Set<int> _busyFavoriteHashes = <int>{};
  final Set<int> _busySubscriptionHashes = <int>{};

  Future<void> _refreshCurrent() async {
    switch (_tab) {
      case _NewsTab.feed:
        await ref.read(thuKitNewsFeedProvider.notifier).refresh();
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
          constraints: const BoxConstraints(maxWidth: 1080),
          child: Padding(
            padding: const EdgeInsets.all(20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    ThudoFilterPill(
                      key: const ValueKey('news-tab-feed'),
                      label: '全部通知',
                      selected: _tab == _NewsTab.feed,
                      onPressed: () => setState(() => _tab = _NewsTab.feed),
                    ),
                    ThudoFilterPill(
                      key: const ValueKey('news-tab-favorites'),
                      label: '我的收藏',
                      selected: _tab == _NewsTab.favorites,
                      onPressed: () =>
                          setState(() => _tab = _NewsTab.favorites),
                    ),
                    ThudoFilterPill(
                      key: const ValueKey('news-tab-subscriptions'),
                      label: '我的订阅',
                      selected: _tab == _NewsTab.subscriptions,
                      onPressed: () =>
                          setState(() => _tab = _NewsTab.subscriptions),
                    ),
                  ],
                ),
                const SizedBox(height: 14),
                Expanded(
                  child: switch (_tab) {
                    _NewsTab.feed => _buildFeedTab(),
                    _NewsTab.favorites => _buildFavoritesTab(),
                    _NewsTab.subscriptions => _buildSubscriptionsTab(),
                  },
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
    return asyncFeed.when(
      loading: () => const Center(child: ThudoActivityIndicator()),
      error: (error, _) => _ErrorRetry(
        message: newsFailureMessage(error),
        onRetry: () => ref.read(thuKitNewsFeedProvider.notifier).refresh(),
      ),
      data: (result) {
        final articles = result.data.articles;
        if (articles.isEmpty) {
          return const Center(child: Text('暂无通知公告'));
        }
        return ListView.separated(
          itemCount: articles.length,
          separatorBuilder: (_, _) => const SizedBox(height: 8),
          itemBuilder: (context, index) => _buildArticleCard(articles[index], index),
        );
      },
    );
  }

  Widget _buildFavoritesTab() {
    final asyncFavs = ref.watch(thuKitNewsFavoritesProvider);
    return asyncFavs.when(
      loading: () => const Center(child: ThudoActivityIndicator()),
      error: (error, _) => _ErrorRetry(
        message: newsFailureMessage(error),
        onRetry: () => ref.invalidate(thuKitNewsFavoritesProvider),
      ),
      data: (result) {
        final articles = result.data.articles;
        if (articles.isEmpty) {
          return const Center(child: Text('暂无收藏通知'));
        }
        return ListView.separated(
          itemCount: articles.length,
          separatorBuilder: (_, _) => const SizedBox(height: 8),
          itemBuilder: (context, index) => _buildArticleCard(articles[index], index),
        );
      },
    );
  }

  Widget _buildSubscriptionsTab() {
    final asyncSubs = ref.watch(thuKitNewsSubscriptionsProvider);
    return asyncSubs.when(
      loading: () => const Center(child: ThudoActivityIndicator()),
      error: (error, _) => _ErrorRetry(
        message: newsFailureMessage(error),
        onRetry: () => ref.invalidate(thuKitNewsSubscriptionsProvider),
      ),
      data: (result) {
        final rules = result.data.rules;
        if (rules.isEmpty) {
          return Center(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Text('尚未配置订阅规则'),
                const SizedBox(height: 12),
                _foruiButton(
                  context,
                  variant: FButtonVariant.secondary,
                  onPress: _openAddSubscriptionDialog,
                  prefix: const Icon(Icons.add, size: 16),
                  child: const Text('添加订阅'),
                ),
              ],
            ),
          );
        }
        return ListView.separated(
          itemCount: rules.length,
          separatorBuilder: (_, _) => const SizedBox(height: 8),
          itemBuilder: (context, index) {
            final rule = rules[index];
            final busy = _busySubscriptionHashes.contains(
              identityHashCode(rule.reference),
            );
            final details = <String>[
              if (rule.channels.isNotEmpty) '栏目：${rule.channels.join('、')}',
              if (rule.sources.isNotEmpty) '发布单位：${rule.sources.join('、')}',
              if (rule.keyword.trim().isNotEmpty) '关键词：${rule.keyword.trim()}',
            ];
            return ThudoSurface(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          rule.title,
                          style: Theme.of(context).textTheme.titleMedium
                              ?.copyWith(fontWeight: FontWeight.w700),
                        ),
                        if (details.isNotEmpty) ...[
                          const SizedBox(height: 4),
                          Text(
                            details.join(' · '),
                            style: Theme.of(context).textTheme.bodySmall,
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
                        : const Icon(Icons.delete_outline),
                  ),
                ],
              ),
            );
          },
        );
      },
    );
  }

  Widget _buildArticleCard(sdk.NewsArticle article, int index) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final busy = _busyFavoriteHashes.contains(
      identityHashCode(article.reference),
    );
    final meta = <String>[
      if (article.source.trim().isNotEmpty) article.source.trim(),
      if (article.channel.trim().isNotEmpty) article.channel.trim(),
      if (article.publishedAt.trim().isNotEmpty) article.publishedAt.trim(),
    ];
    return ThudoSurface(
      padding: EdgeInsets.zero,
      child: ThudoTappable(
        onTap: () => unawaited(_openArticleDetail(article)),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      article.title,
                      style: theme.textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    if (meta.isNotEmpty) ...[
                      const SizedBox(height: 4),
                      Text(
                        meta.join(' · '),
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: scheme.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              const SizedBox(width: 8),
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
                        color: article.favorited ? scheme.primary : null,
                      ),
              ),
            ],
          ),
        ),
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
    final scheme = Theme.of(context).colorScheme;
    return ServiceFeatureFrame(
      title: Text(detail?.title.isNotEmpty == true ? detail!.title : widget.article.title),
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
              color: _favorited ? scheme.primary : null,
            ),
          ),
        const ServiceCloseButton(),
      ],
      content: SizedBox(
        width: 640,
        height: 460,
        child: _loading
            ? const Center(child: ThudoActivityIndicator())
            : _error != null
            ? _ErrorRetry(message: _error!, onRetry: _load)
            : SingleChildScrollView(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    SelectableText(
                      detail!.summary.isNotEmpty
                          ? detail.summary
                          : detail.contentHtml.replaceAll(
                              RegExp(r'<[^>]*>'),
                              '',
                            ),
                    ),
                    if (detail.attachments.isNotEmpty) ...[
                      const SizedBox(height: 16),
                      Text(
                        '附件（${detail.attachments.length}）',
                        style: Theme.of(context).textTheme.titleSmall,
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
                              child: ThudoSurface(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 12,
                                  vertical: 10,
                                ),
                                child: Row(
                                  children: [
                                    const Icon(Icons.attach_file, size: 16),
                                    const SizedBox(width: 8),
                                    Expanded(child: Text(att.name)),
                                    if (fileId != null)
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
                                ),
                              ),
                            );
                          },
                        ),
                    ],
                  ],
                ),
              ),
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
    final canSubmit =
        _channel != null ||
        _source != null ||
        _keywordCtrl.text.trim().isNotEmpty;
    return AlertDialog(
      title: const Text('添加订阅规则'),
      content: SizedBox(
        width: 420,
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
                      (c) => DropdownMenuItem(value: c, child: Text(c.title)),
                    )
                    .toList(growable: false),
                onChanged: (v) => setState(() => _channel = v),
              ),
              const SizedBox(height: 12),
            ],
            if (widget.catalog.sources.isNotEmpty) ...[
              DropdownButtonFormField<sdk.NewsSource>(
                initialValue: _source,
                decoration: const InputDecoration(labelText: '选择发布单位（可选）'),
                items: widget.catalog.sources
                    .map(
                      (s) => DropdownMenuItem(value: s, child: Text(s.name)),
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
                  keyword: _keywordCtrl.text.trim(),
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
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            message,
            style: TextStyle(color: Theme.of(context).colorScheme.error),
          ),
          const SizedBox(height: 12),
          _foruiButton(
            context,
            variant: FButtonVariant.outline,
            onPress: onRetry,
            prefix: const Icon(Icons.refresh, size: 16),
            child: const Text('重试'),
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
