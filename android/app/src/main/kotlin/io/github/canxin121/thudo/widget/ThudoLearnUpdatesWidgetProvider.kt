package io.github.canxin121.thudo.widget

import android.content.Context
import android.view.View
import android.widget.RemoteViews
import io.github.canxin121.thudo.R

class ThudoLearnUpdatesWidgetProvider : ThudoBaseWidgetProvider() {

    override fun buildViews(
        context: Context,
        snapshot: ThudoWidgetSnapshot?,
        nowMs: Long,
        isCompact: Boolean,
        minWidthDp: Int,
        minHeightDp: Int,
    ): RemoteViews {
        val views = RemoteViews(context.packageName, R.layout.widget_thudo_learn_updates)
        val config = snapshot?.config ?: ThudoWidgetConfig()
        val palette = ThudoWidgetUiHelper.applyRootTheme(views, context, config, isCompact)
        ThudoWidgetUiHelper.bindRefreshButton(views, context, ThudoWidgetUiHelper.SCOPE_LEARN_UPDATES)

        if (snapshot == null || !snapshot.isAuthenticated) {
            ThudoWidgetUiHelper.bindAuthRequiredState(views, context, snapshot, palette)
            return views
        }

        ThudoWidgetUiHelper.bindRootOpen(views, context, ThudoWidgetUiHelper.TARGET_LEARN)

        val learn = snapshot.learnUpdates
        ThudoWidgetUiHelper.bindFreshness(
            views = views,
            context = context,
            fetchedAtMs = learn?.fetchedAtMs ?: snapshot.generatedAtMs,
            staleAfterSec = learn?.staleAfterSec ?: 7200L,
            nowMs = nowMs,
            config = config,
            palette = palette,
            isCompact = isCompact,
        )

        val items = learn?.items.orEmpty()
        val unread = maxOf(learn?.unreadCount ?: 0, items.size)
        ThudoWidgetUiHelper.bindHeaderBadge(
            views = views,
            text = if (unread > 0) "${unread} 条未读" else null,
            palette = palette,
            isCompact = isCompact,
        )

        if (items.isEmpty()) {
            ThudoWidgetUiHelper.bindEmptyState(
                views = views,
                context = context,
                title = context.getString(R.string.widget_learn_updates_empty),
                subtitle = context.getString(R.string.widget_learn_updates_empty_sub),
                target = ThudoWidgetUiHelper.TARGET_LEARN,
                palette = palette,
            )
            return views
        }

        ThudoWidgetUiHelper.showContent(views)

        var hwCount = 0f
        var fileCount = 0f
        var noticeCount = 0f
        for (item in items) {
            when (item.kind.lowercase()) {
                "homework", "assignment", "ddl" -> hwCount += 1f
                "file", "document", "courseware" -> fileCount += 1f
                else -> noticeCount += 1f
            }
        }
        val segBitmap = ThudoWidgetCanvasRenderer.renderSegmentedBarBitmap(
            context = context,
            segments = listOf(
                hwCount to palette.warningColor,
                fileCount to palette.successColor,
                noticeCount to palette.accentColor,
            ),
            trackColor = palette.borderColor,
            widthDp = if (isCompact) 140f else 240f,
            heightDp = 4f,
        )
        views.setImageViewBitmap(R.id.learn_segmented_bar, segBitmap)

        val showRow4 = !isCompact && minHeightDp >= 200
        bindLearnRow(
            views, items.getOrNull(0), nowMs, palette,
            R.id.learn_row_1, R.id.learn_bar_1, R.id.learn_title_1, R.id.learn_meta_1, R.id.learn_pill_1,
        )
        bindLearnRow(
            views, items.getOrNull(1), nowMs, palette,
            R.id.learn_row_2, R.id.learn_bar_2, R.id.learn_title_2, R.id.learn_meta_2, R.id.learn_pill_2,
        )
        bindLearnRow(
            views, if (isCompact) null else items.getOrNull(2), nowMs, palette,
            R.id.learn_row_3, R.id.learn_bar_3, R.id.learn_title_3, R.id.learn_meta_3, R.id.learn_pill_3,
        )
        bindLearnRow(
            views, if (showRow4) items.getOrNull(3) else null, nowMs, palette,
            R.id.learn_row_4, R.id.learn_bar_4, R.id.learn_title_4, R.id.learn_meta_4, R.id.learn_pill_4,
        )

        return views
    }

    private fun bindLearnRow(
        views: RemoteViews,
        item: LearnUpdateItem?,
        nowMs: Long,
        palette: ThudoWidgetUiHelper.ResolvedPalette,
        rowId: Int,
        barId: Int,
        titleId: Int,
        metaId: Int,
        pillId: Int,
    ) {
        if (item == null) {
            views.setViewVisibility(rowId, View.GONE)
            return
        }
        views.setViewVisibility(rowId, View.VISIBLE)
        views.setInt(rowId, "setBackgroundResource", palette.innerCardBgRes)

        val (kindLabel, tone) = resolveKindMeta(item.kind)
        ThudoWidgetUiHelper.applyBarColor(views, barId, ThudoWidgetUiHelper.toneColor(palette, tone))
        views.setTextViewText(titleId, item.title)
        views.setTextColor(titleId, palette.textPrimary)

        val meta = buildString {
            if (item.courseName.isNotBlank()) {
                append(item.courseName)
            }
            val pub = item.publishedAtMs
            if (pub != null && pub > 0L) {
                if (isNotEmpty()) append(" · ")
                append(ThudoWidgetUiHelper.formatRelativePast(pub, nowMs))
            }
        }
        if (meta.isNotBlank()) {
            views.setViewVisibility(metaId, View.VISIBLE)
            views.setTextViewText(metaId, meta)
            views.setTextColor(metaId, palette.textSecondary)
        } else {
            views.setViewVisibility(metaId, View.GONE)
        }

        views.setTextViewText(pillId, kindLabel)
        ThudoWidgetUiHelper.applyPillStyle(views, pillId, tone, palette)
    }

    private fun resolveKindMeta(kind: String): Pair<String, ThudoWidgetUiHelper.BadgeTone> {
        return when (kind.lowercase()) {
            "homework", "assignment", "ddl" -> "作业" to ThudoWidgetUiHelper.BadgeTone.WARNING
            "notice", "announcement", "notification" -> "公告" to ThudoWidgetUiHelper.BadgeTone.ACCENT
            "file", "document", "courseware" -> "课件" to ThudoWidgetUiHelper.BadgeTone.SUCCESS
            "grade", "score" -> "成绩" to ThudoWidgetUiHelper.BadgeTone.SUCCESS
            "discussion", "question" -> "讨论" to ThudoWidgetUiHelper.BadgeTone.NEUTRAL
            else -> "动态" to ThudoWidgetUiHelper.BadgeTone.ACCENT
        }
    }
}
