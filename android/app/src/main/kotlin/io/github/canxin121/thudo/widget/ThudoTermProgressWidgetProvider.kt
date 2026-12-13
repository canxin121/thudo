package io.github.canxin121.thudo.widget

import android.content.Context
import android.view.View
import android.widget.RemoteViews
import io.github.canxin121.thudo.R
import kotlin.math.max

class ThudoTermProgressWidgetProvider : ThudoBaseWidgetProvider() {

    override fun buildViews(
        context: Context,
        snapshot: ThudoWidgetSnapshot?,
        nowMs: Long,
        isCompact: Boolean,
        minWidthDp: Int,
        minHeightDp: Int,
    ): RemoteViews {
        val views = RemoteViews(context.packageName, R.layout.widget_thudo_term_progress)
        val config = snapshot?.config ?: ThudoWidgetConfig()
        val palette = ThudoWidgetUiHelper.applyRootTheme(views, context, config, isCompact)
        ThudoWidgetUiHelper.bindRefreshButton(views, context, ThudoWidgetUiHelper.SCOPE_ALL)

        val hasPublicCalendar = snapshot != null && (
            snapshot.currentWeek != null ||
                (snapshot.semesterFirstDayMs != null && snapshot.semesterLastDayMs != null)
            )
        if (snapshot == null || (!snapshot.isAuthenticated && !hasPublicCalendar)) {
            ThudoWidgetUiHelper.bindAuthRequiredState(views, context, snapshot, palette)
            return views
        }

        ThudoWidgetUiHelper.bindRootOpen(views, context, ThudoWidgetUiHelper.TARGET_CALENDAR)
        ThudoWidgetUiHelper.bindHeaderBadge(views, null, palette, isCompact)
        ThudoWidgetUiHelper.bindFreshness(
            views = views,
            context = context,
            fetchedAtMs = snapshot.generatedAtMs,
            staleAfterSec = 0L,
            nowMs = nowMs,
            config = config,
            palette = palette,
            isCompact = isCompact,
        )

        val firstDay = snapshot.semesterFirstDayMs
        val lastDay = snapshot.semesterLastDayMs
        val weekMs = 7L * ThudoWidgetUiHelper.DAY_MS

        // Live offline week & total-week computation matching Swift's TermProgress logic
        val resolvedWeekCount: Int? = when {
            snapshot.weekCount != null && snapshot.weekCount > 0 -> snapshot.weekCount
            firstDay != null && lastDay != null && lastDay > firstDay ->
                (((lastDay - firstDay) / weekMs) + 1L).toInt().coerceIn(1, 24)
            else -> null
        }

        val resolvedCurrentWeek: Int? = when {
            firstDay != null && lastDay != null && lastDay > firstDay -> {
                when {
                    nowMs < firstDay -> 0
                    nowMs > lastDay -> resolvedWeekCount ?: snapshot.currentWeek
                    else -> (((nowMs - firstDay) / weekMs) + 1L).toInt().coerceAtLeast(1)
                }
            }
            else -> snapshot.currentWeek
        }

        if (resolvedCurrentWeek == null && (firstDay == null || lastDay == null)) {
            ThudoWidgetUiHelper.bindEmptyState(
                views = views,
                context = context,
                title = context.getString(R.string.widget_term_empty),
                subtitle = context.getString(R.string.widget_term_empty_sub),
                target = ThudoWidgetUiHelper.TARGET_CALENDAR,
                palette = palette,
            )
            return views
        }

        ThudoWidgetUiHelper.showContent(views)

        val weekDisplay = when {
            firstDay != null && nowMs < firstDay -> "未开学"
            lastDay != null && nowMs > lastDay -> "假期中"
            resolvedCurrentWeek != null && resolvedCurrentWeek > 0 -> "第 $resolvedCurrentWeek 周"
            else -> "假期中"
        }
        views.setTextViewText(R.id.term_week_value, weekDisplay)
        views.setTextColor(R.id.term_week_value, palette.textPrimary)

        if (resolvedWeekCount != null && resolvedWeekCount > 0) {
            views.setViewVisibility(R.id.term_week_total, View.VISIBLE)
            views.setTextViewText(R.id.term_week_total, "/ 共 $resolvedWeekCount 周")
            views.setTextColor(R.id.term_week_total, palette.textSecondary)
        } else {
            views.setViewVisibility(R.id.term_week_total, View.GONE)
        }

        val semLabel = snapshot.semesterLabel.orEmpty()
        if (semLabel.isNotBlank()) {
            views.setViewVisibility(R.id.term_semester_label, View.VISIBLE)
            views.setTextViewText(R.id.term_semester_label, semLabel)
            views.setTextColor(R.id.term_semester_label, palette.textSecondary)
        } else {
            views.setViewVisibility(R.id.term_semester_label, View.GONE)
        }

        val progressPct: Int
        val remainingText: String
        if (firstDay != null && lastDay != null && lastDay > firstDay) {
            val span = (lastDay - firstDay).toDouble()
            val elapsed = (nowMs - firstDay).toDouble()
            progressPct = ((elapsed / span) * 100.0).toInt().coerceIn(0, 100)
            val remainingDays = max(0L, (lastDay - nowMs + ThudoWidgetUiHelper.DAY_MS - 1) / ThudoWidgetUiHelper.DAY_MS)
            remainingText = when {
                nowMs < firstDay -> "距开学 ${
                    max(1L, (firstDay - nowMs + ThudoWidgetUiHelper.DAY_MS - 1) / ThudoWidgetUiHelper.DAY_MS)
                } 天"
                remainingDays == 0L -> "本学期已结束"
                else -> "剩 $remainingDays 天"
            }
        } else if (resolvedCurrentWeek != null && resolvedWeekCount != null && resolvedWeekCount > 0) {
            progressPct = ((resolvedCurrentWeek.toDouble() / resolvedWeekCount.toDouble()) * 100.0).toInt().coerceIn(0, 100)
            val remWeeks = max(0, resolvedWeekCount - resolvedCurrentWeek)
            remainingText = if (remWeeks == 0) "最后一周" else "剩 $remWeeks 周"
        } else {
            progressPct = 0
            remainingText = ""
        }

        val ringBitmap = ThudoWidgetCanvasRenderer.renderArcGaugeBitmap(
            context = context,
            progress = progressPct / 100f,
            sweepDegrees = 360f,
            widthDp = 44f,
            heightDp = 44f,
            strokeDp = 5.5f,
            fillColor = palette.accentColor,
            trackColor = palette.borderColor,
        )
        views.setImageViewBitmap(R.id.term_ring_image, ringBitmap)

        val totalWeeksForGrid = (resolvedWeekCount ?: 16).coerceIn(1, 24)
        val elapsedWeeksForGrid = (resolvedCurrentWeek ?: 0).coerceIn(0, totalWeeksForGrid)
        val dotGridBitmap = ThudoWidgetCanvasRenderer.renderDotMatrixBitmap(
            context = context,
            activeCount = elapsedWeeksForGrid,
            totalCount = totalWeeksForGrid,
            activeColor = palette.accentColor,
            inactiveColor = palette.borderColor,
            widthDp = if (isCompact) 140f else 220f,
            heightDp = 18f,
            maxDotsPerRow = 8,
            capThreshold = 24,
        )
        views.setImageViewBitmap(R.id.term_dot_grid_image, dotGridBitmap)
        views.setViewVisibility(R.id.term_progress_bar, View.GONE)

        views.setTextViewText(R.id.term_percent_text, "$progressPct%")
        views.setTextColor(R.id.term_percent_text, palette.accentColor)
        views.setTextViewText(R.id.term_remaining_text, remainingText)
        views.setTextColor(R.id.term_remaining_text, palette.textTertiary)

        return views
    }
}
