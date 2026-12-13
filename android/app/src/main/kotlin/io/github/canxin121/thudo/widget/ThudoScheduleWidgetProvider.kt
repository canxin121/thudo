package io.github.canxin121.thudo.widget

import android.content.Context
import android.view.View
import android.widget.RemoteViews
import io.github.canxin121.thudo.R

class ThudoScheduleWidgetProvider : ThudoBaseWidgetProvider() {

    override fun buildViews(
        context: Context,
        snapshot: ThudoWidgetSnapshot?,
        nowMs: Long,
        isCompact: Boolean,
        minWidthDp: Int,
        minHeightDp: Int,
    ): RemoteViews {
        val views = RemoteViews(context.packageName, R.layout.widget_thudo_schedule)
        val config = snapshot?.config ?: ThudoWidgetConfig()
        val palette = ThudoWidgetUiHelper.applyRootTheme(views, context, config, isCompact)
        ThudoWidgetUiHelper.bindRefreshButton(views, context, ThudoWidgetUiHelper.SCOPE_SCHEDULE)

        if (snapshot == null || !snapshot.isAuthenticated) {
            ThudoWidgetUiHelper.bindAuthRequiredState(views, context, snapshot, palette)
            return views
        }

        ThudoWidgetUiHelper.bindRootOpen(views, context, ThudoWidgetUiHelper.TARGET_SCHEDULE)

        val schedule = snapshot.schedule
        ThudoWidgetUiHelper.bindFreshness(
            views = views,
            context = context,
            fetchedAtMs = schedule?.fetchedAtMs ?: snapshot.generatedAtMs,
            staleAfterSec = schedule?.staleAfterSec ?: 0L,
            nowMs = nowMs,
            config = config,
            palette = palette,
            isCompact = isCompact,
        )

        val allEvents = schedule?.events.orEmpty()
        val todayEvents = ThudoWidgetUiHelper.filterTodayEvents(allEvents, nowMs)
        val remainingToday = ThudoWidgetUiHelper.filterRemainingTodayEvents(allEvents, nowMs)
        val tomorrowEvents = if (remainingToday.isEmpty() && config.showTomorrowPreview) {
            ThudoWidgetUiHelper.filterTomorrowEvents(allEvents, nowMs)
        } else {
            emptyList()
        }

        val isTomorrowPreview = remainingToday.isEmpty() && tomorrowEvents.isNotEmpty()
        val displayEvents = if (isTomorrowPreview) tomorrowEvents else remainingToday

        val headerBadge = if (isTomorrowPreview) {
            context.getString(R.string.widget_tomorrow_preview_badge)
        } else {
            ThudoWidgetUiHelper.formatWeekBadge(snapshot)
        }
        ThudoWidgetUiHelper.bindHeaderBadge(views, headerBadge, palette, isCompact)

        if (displayEvents.isEmpty()) {
            val emptyTitle = if (todayEvents.isNotEmpty()) {
                context.getString(R.string.widget_schedule_empty_done)
            } else {
                context.getString(R.string.widget_schedule_empty_none)
            }
            ThudoWidgetUiHelper.bindEmptyState(
                views = views,
                context = context,
                title = emptyTitle,
                subtitle = context.getString(R.string.widget_schedule_empty_sub),
                target = ThudoWidgetUiHelper.TARGET_SCHEDULE,
                palette = palette,
            )
            return views
        }

        ThudoWidgetUiHelper.showContent(views)

        val primary = displayEvents[0]
        val isOngoing = !isTomorrowPreview && primary.startsAtMs <= nowMs && nowMs < primary.endsAtMs
        val primaryBarColor = ThudoWidgetUiHelper.parseAccentColor(palette, primary.accentHex)

        views.setInt(R.id.schedule_primary_card, "setBackgroundResource", palette.innerCardBgRes)
        ThudoWidgetUiHelper.applyBarColor(views, R.id.schedule_primary_bar, primaryBarColor)
        views.setTextViewText(R.id.schedule_primary_title, primary.title)
        views.setTextColor(R.id.schedule_primary_title, palette.textPrimary)

        val timeRange = ThudoWidgetUiHelper.formatCourseTimeRange(primary)
        val showLoc = config.showCourseLocation && primary.location.isNotBlank() && !isCompact
        val metaText = if (showLoc) "$timeRange · ${primary.location}" else timeRange
        views.setTextViewText(R.id.schedule_primary_meta, metaText)
        views.setTextColor(R.id.schedule_primary_meta, palette.textSecondary)

        if (isOngoing && primary.endsAtMs > primary.startsAtMs) {
            val elapsedRatio = ((nowMs - primary.startsAtMs).toFloat() /
                (primary.endsAtMs - primary.startsAtMs).toFloat()).coerceIn(0f, 1f)
            val barBitmap = ThudoWidgetCanvasRenderer.renderProgressBarBitmap(
                context = context,
                progress = elapsedRatio,
                fillColor = palette.successColor,
                trackColor = palette.borderColor,
                widthDp = if (isCompact) 120f else 210f,
                heightDp = 4f,
            )
            views.setViewVisibility(R.id.schedule_ongoing_bar, View.VISIBLE)
            views.setImageViewBitmap(R.id.schedule_ongoing_bar, barBitmap)
        } else {
            views.setViewVisibility(R.id.schedule_ongoing_bar, View.GONE)
        }

        if (isCompact) {
            views.setViewVisibility(R.id.schedule_primary_pill, View.GONE)
        } else {
            views.setViewVisibility(R.id.schedule_primary_pill, View.VISIBLE)
            when {
                isTomorrowPreview -> {
                    views.setTextViewText(
                        R.id.schedule_primary_pill,
                        context.getString(R.string.widget_tomorrow_preview_badge),
                    )
                    ThudoWidgetUiHelper.applyPillStyle(
                        views,
                        R.id.schedule_primary_pill,
                        ThudoWidgetUiHelper.BadgeTone.ACCENT,
                        palette,
                    )
                }
                isOngoing -> {
                    views.setTextViewText(
                        R.id.schedule_primary_pill,
                        context.getString(R.string.widget_ongoing),
                    )
                    ThudoWidgetUiHelper.applyPillStyle(
                        views,
                        R.id.schedule_primary_pill,
                        ThudoWidgetUiHelper.BadgeTone.SUCCESS,
                        palette,
                    )
                }
                else -> {
                    views.setTextViewText(
                        R.id.schedule_primary_pill,
                        ThudoWidgetUiHelper.formatCourseCountdown(primary.startsAtMs, nowMs),
                    )
                    ThudoWidgetUiHelper.applyPillStyle(
                        views,
                        R.id.schedule_primary_pill,
                        ThudoWidgetUiHelper.BadgeTone.ACCENT,
                        palette,
                    )
                }
            }
        }

        bindSubsequentRow(
            views = views,
            event = displayEvents.getOrNull(1),
            config = config,
            palette = palette,
            isCompact = isCompact,
            rowId = R.id.schedule_next_row_1,
            barId = R.id.schedule_next_bar_1,
            timeId = R.id.schedule_next_time_1,
            titleId = R.id.schedule_next_title_1,
            locationId = R.id.schedule_next_location_1,
        )
        bindSubsequentRow(
            views = views,
            event = if (isCompact) null else displayEvents.getOrNull(2),
            config = config,
            palette = palette,
            isCompact = isCompact,
            rowId = R.id.schedule_next_row_2,
            barId = R.id.schedule_next_bar_2,
            timeId = R.id.schedule_next_time_2,
            titleId = R.id.schedule_next_title_2,
            locationId = R.id.schedule_next_location_2,
        )

        return views
    }

    private fun bindSubsequentRow(
        views: RemoteViews,
        event: ScheduleEventItem?,
        config: ThudoWidgetConfig,
        palette: ThudoWidgetUiHelper.ResolvedPalette,
        isCompact: Boolean,
        rowId: Int,
        barId: Int,
        timeId: Int,
        titleId: Int,
        locationId: Int,
    ) {
        if (event == null) {
            views.setViewVisibility(rowId, View.GONE)
            return
        }
        views.setViewVisibility(rowId, View.VISIBLE)
        ThudoWidgetUiHelper.applyBarColor(
            views,
            barId,
            ThudoWidgetUiHelper.parseAccentColor(palette, event.accentHex),
        )
        views.setTextViewText(timeId, ThudoWidgetUiHelper.formatCourseStartLabel(event))
        views.setTextColor(timeId, palette.textSecondary)
        views.setTextViewText(titleId, event.title)
        views.setTextColor(titleId, palette.textPrimary)
        if (config.showCourseLocation && !isCompact && event.location.isNotBlank()) {
            views.setViewVisibility(locationId, View.VISIBLE)
            views.setTextViewText(locationId, event.location)
            views.setTextColor(locationId, palette.textTertiary)
        } else {
            views.setViewVisibility(locationId, View.GONE)
        }
    }
}
