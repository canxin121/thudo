package io.github.canxin121.thudo.widget

import android.content.Context
import android.view.View
import android.widget.RemoteViews
import io.github.canxin121.thudo.R

class ThudoTodoWidgetProvider : ThudoBaseWidgetProvider() {

    override fun buildViews(
        context: Context,
        snapshot: ThudoWidgetSnapshot?,
        nowMs: Long,
        isCompact: Boolean,
        minWidthDp: Int,
        minHeightDp: Int,
    ): RemoteViews {
        val views = RemoteViews(context.packageName, R.layout.widget_thudo_todo)
        val config = snapshot?.config ?: ThudoWidgetConfig()
        val palette = ThudoWidgetUiHelper.applyRootTheme(views, context, config, isCompact)
        ThudoWidgetUiHelper.bindRefreshButton(views, context, ThudoWidgetUiHelper.SCOPE_TODOS)

        if (snapshot == null || !snapshot.isAuthenticated) {
            ThudoWidgetUiHelper.bindAuthRequiredState(views, context, snapshot, palette)
            return views
        }

        ThudoWidgetUiHelper.bindRootOpen(views, context, ThudoWidgetUiHelper.TARGET_TODOS)

        val todos = snapshot.todos
        ThudoWidgetUiHelper.bindFreshness(
            views = views,
            context = context,
            fetchedAtMs = todos?.fetchedAtMs ?: snapshot.generatedAtMs,
            staleAfterSec = todos?.staleAfterSec ?: 0L,
            nowMs = nowMs,
            config = config,
            palette = palette,
            isCompact = isCompact,
        )

        val upcoming = ThudoWidgetUiHelper.filterUpcomingTodos(todos?.items.orEmpty(), nowMs)
        val pendingCount = ThudoWidgetUiHelper.resolveUpcomingTodoCount(todos, nowMs)
        ThudoWidgetUiHelper.bindHeaderBadge(
            views = views,
            text = if (pendingCount > 0) "${pendingCount} 项待办" else null,
            palette = palette,
            isCompact = isCompact,
        )

        if (upcoming.isEmpty()) {
            ThudoWidgetUiHelper.bindEmptyState(
                views = views,
                context = context,
                title = context.getString(R.string.widget_todo_empty),
                subtitle = context.getString(R.string.widget_todo_empty_sub),
                target = ThudoWidgetUiHelper.TARGET_TODOS,
                palette = palette,
            )
            return views
        }

        ThudoWidgetUiHelper.showContent(views)

        var overdueCount = 0f
        var urgentCount = 0f
        var upcomingCount = 0f
        for (item in upcoming) {
            when (ThudoWidgetUiHelper.formatTodoCountdown(item, nowMs, config.ddlUrgentHours).tone) {
                ThudoWidgetUiHelper.BadgeTone.DANGER -> overdueCount += 1f
                ThudoWidgetUiHelper.BadgeTone.WARNING -> urgentCount += 1f
                else -> upcomingCount += 1f
            }
        }
        val urgencyBar = ThudoWidgetCanvasRenderer.renderSegmentedBarBitmap(
            context = context,
            segments = listOf(
                overdueCount to palette.dangerColor,
                urgentCount to palette.warningColor,
                upcomingCount to palette.accentColor,
            ),
            trackColor = palette.borderColor,
            widthDp = if (isCompact) 140f else 240f,
            heightDp = 4f,
        )
        views.setImageViewBitmap(R.id.todo_segmented_bar, urgencyBar)

        bindTodoRow(
            views = views,
            item = upcoming.getOrNull(0),
            nowMs = nowMs,
            config = config,
            palette = palette,
            isCompact = isCompact,
            rowId = R.id.todo_row_1,
            barId = R.id.todo_bar_1,
            titleId = R.id.todo_title_1,
            subId = R.id.todo_sub_1,
            pillId = R.id.todo_pill_1,
        )
        bindTodoRow(
            views = views,
            item = upcoming.getOrNull(1),
            nowMs = nowMs,
            config = config,
            palette = palette,
            isCompact = isCompact,
            rowId = R.id.todo_row_2,
            barId = R.id.todo_bar_2,
            titleId = R.id.todo_title_2,
            subId = R.id.todo_sub_2,
            pillId = R.id.todo_pill_2,
        )
        bindTodoRow(
            views = views,
            item = if (isCompact) null else upcoming.getOrNull(2),
            nowMs = nowMs,
            config = config,
            palette = palette,
            isCompact = isCompact,
            rowId = R.id.todo_row_3,
            barId = R.id.todo_bar_3,
            titleId = R.id.todo_title_3,
            subId = R.id.todo_sub_3,
            pillId = R.id.todo_pill_3,
        )

        return views
    }

    private fun bindTodoRow(
        views: RemoteViews,
        item: TodoItem?,
        nowMs: Long,
        config: ThudoWidgetConfig,
        palette: ThudoWidgetUiHelper.ResolvedPalette,
        isCompact: Boolean,
        rowId: Int,
        barId: Int,
        titleId: Int,
        subId: Int,
        pillId: Int,
    ) {
        if (item == null) {
            views.setViewVisibility(rowId, View.GONE)
            return
        }
        views.setViewVisibility(rowId, View.VISIBLE)
        views.setInt(rowId, "setBackgroundResource", palette.innerCardBgRes)

        val countdown = ThudoWidgetUiHelper.formatTodoCountdown(item, nowMs, config.ddlUrgentHours)
        ThudoWidgetUiHelper.applyBarColor(views, barId, ThudoWidgetUiHelper.toneColor(palette, countdown.tone))
        views.setTextViewText(titleId, item.title)
        views.setTextColor(titleId, palette.textPrimary)

        val cleanDesc = ThudoWidgetUiHelper.cleanTodoDescription(item.description)
        val subtitle = buildString {
            if (item.dueLabel.isNotBlank()) {
                append(item.dueLabel)
            }
            if (cleanDesc.isNotBlank()) {
                if (isNotEmpty()) append(" · ")
                append(cleanDesc)
            }
        }
        if (!isCompact && subtitle.isNotBlank()) {
            views.setViewVisibility(subId, View.VISIBLE)
            views.setTextViewText(subId, subtitle)
            views.setTextColor(subId, palette.textSecondary)
        } else {
            views.setViewVisibility(subId, View.GONE)
        }

        views.setTextViewText(pillId, countdown.label)
        ThudoWidgetUiHelper.applyPillStyle(views, pillId, countdown.tone, palette)
    }
}
