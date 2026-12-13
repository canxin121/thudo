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

        if (snapshot == null || !snapshot.isAuthenticated) {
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

        val currentWeek = snapshot.currentWeek
        val weekCount = snapshot.weekCount
        val firstDay = snapshot.semesterFirstDayMs
        val lastDay = snapshot.semesterLastDayMs

        if (currentWeek == null && (firstDay == null || lastDay == null)) {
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

        val weekDisplay = if (currentWeek != null && currentWeek > 0) {
            "第 $currentWeek 周"
        } else {
            "假期中"
        }
        views.setTextViewText(R.id.term_week_value, weekDisplay)
        views.setTextColor(R.id.term_week_value, palette.textPrimary)

        if (weekCount != null && weekCount > 0) {
            views.setViewVisibility(R.id.term_week_total, View.VISIBLE)
            views.setTextViewText(R.id.term_week_total, "/ 共 $weekCount 周")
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
        } else if (currentWeek != null && weekCount != null && weekCount > 0) {
            progressPct = ((currentWeek.toDouble() / weekCount.toDouble()) * 100.0).toInt().coerceIn(0, 100)
            val remWeeks = max(0, weekCount - currentWeek)
            remainingText = if (remWeeks == 0) "最后一周" else "剩 $remWeeks 周"
        } else {
            progressPct = 0
            remainingText = ""
        }

        views.setProgressBar(R.id.term_progress_bar, 100, progressPct, false)
        views.setTextViewText(R.id.term_percent_text, "$progressPct%")
        views.setTextColor(R.id.term_percent_text, palette.accentColor)
        views.setTextViewText(R.id.term_remaining_text, remainingText)
        views.setTextColor(R.id.term_remaining_text, palette.textTertiary)

        return views
    }
}
