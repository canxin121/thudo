package io.github.canxin121.thudo.widget

import android.content.Context
import android.graphics.Color
import android.view.View
import android.widget.RemoteViews
import io.github.canxin121.thudo.R
import java.util.Calendar
import java.util.TimeZone

class ThudoExamWidgetProvider : ThudoBaseWidgetProvider() {

    override fun buildViews(
        context: Context,
        snapshot: ThudoWidgetSnapshot?,
        nowMs: Long,
        isCompact: Boolean,
        minWidthDp: Int,
        minHeightDp: Int,
    ): RemoteViews {
        val views = RemoteViews(context.packageName, R.layout.widget_thudo_exam)
        val config = snapshot?.config ?: ThudoWidgetConfig()
        val palette = ThudoWidgetUiHelper.applyRootTheme(views, context, config, isCompact)
        ThudoWidgetUiHelper.bindRefreshButton(views, context, ThudoWidgetUiHelper.SCOPE_EXAM)

        if (snapshot == null || !snapshot.isAuthenticated) {
            ThudoWidgetUiHelper.bindAuthRequiredState(views, context, snapshot, palette)
            return views
        }

        ThudoWidgetUiHelper.bindRootOpen(views, context, ThudoWidgetUiHelper.TARGET_EXAM)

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

        val upcomingExams = ThudoWidgetUiHelper.filterUpcomingExams(
            schedule?.events.orEmpty(),
            nowMs,
        )
        ThudoWidgetUiHelper.bindHeaderBadge(
            views = views,
            text = if (upcomingExams.isNotEmpty()) "共 ${upcomingExams.size} 场" else null,
            palette = palette,
            isCompact = isCompact,
        )

        if (upcomingExams.isEmpty()) {
            ThudoWidgetUiHelper.bindEmptyState(
                views = views,
                context = context,
                title = context.getString(R.string.widget_exam_empty),
                subtitle = context.getString(R.string.widget_exam_empty_sub),
                target = ThudoWidgetUiHelper.TARGET_EXAM,
                palette = palette,
            )
            return views
        }

        ThudoWidgetUiHelper.showContent(views)

        val primary = upcomingExams[0]
        val countdown = ThudoWidgetUiHelper.formatExamCountdown(primary, nowMs)
        val badgeHeaderColor = ThudoWidgetUiHelper.toneColor(palette, countdown.tone)
        views.setInt(R.id.exam_primary_card, "setBackgroundResource", palette.innerCardBgRes)
        views.setViewVisibility(R.id.exam_primary_bar, View.GONE)

        val cal = Calendar.getInstance(TimeZone.getTimeZone("Asia/Shanghai")).apply {
            timeInMillis = primary.startsAtMs
        }
        val monthStr = "${cal.get(Calendar.MONTH) + 1}月"
        val dayStr = "${cal.get(Calendar.DAY_OF_MONTH)}"
        val badgeBodyBg = if (palette.isDarkEffective || palette.isPurple) {
            Color.argb(38, 255, 255, 255)
        } else {
            Color.WHITE
        }
        val calBitmap = ThudoWidgetCanvasRenderer.renderTearOffCalendarBitmap(
            context = context,
            monthText = monthStr,
            dayText = dayStr,
            headerColor = badgeHeaderColor,
            bodyBgColor = badgeBodyBg,
            dayTextColor = palette.textPrimary,
            borderColor = palette.borderColor,
        )
        views.setImageViewBitmap(R.id.exam_calendar_badge, calBitmap)
        views.setTextViewText(R.id.exam_primary_title, primary.title)
        views.setTextColor(R.id.exam_primary_title, palette.textPrimary)

        val datePart = "${ThudoWidgetUiHelper.formatMonthDay(primary.startsAtMs)} ${
            ThudoWidgetUiHelper.formatCourseTimeRange(primary)
        }"
        val showLoc = config.showCourseLocation && primary.location.isNotBlank() && !isCompact
        val metaText = if (showLoc) "$datePart · ${primary.location}" else datePart
        views.setTextViewText(R.id.exam_primary_meta, metaText)
        views.setTextColor(R.id.exam_primary_meta, palette.textSecondary)

        views.setTextViewText(R.id.exam_primary_countdown, countdown.label)
        ThudoWidgetUiHelper.applyPillStyle(views, R.id.exam_primary_countdown, countdown.tone, palette)

        val second = if (isCompact) null else upcomingExams.getOrNull(1)
        if (second != null) {
            val secondCountdown = ThudoWidgetUiHelper.formatExamCountdown(second, nowMs)
            views.setViewVisibility(R.id.exam_next_row_1, View.VISIBLE)
            ThudoWidgetUiHelper.applyBarColor(
                views,
                R.id.exam_next_bar_1,
                ThudoWidgetUiHelper.toneColor(palette, secondCountdown.tone),
            )
            views.setTextViewText(R.id.exam_next_title_1, second.title)
            views.setTextColor(R.id.exam_next_title_1, palette.textPrimary)
            views.setTextViewText(
                R.id.exam_next_date_1,
                "${ThudoWidgetUiHelper.formatMonthDay(second.startsAtMs)} ${
                    ThudoWidgetUiHelper.formatCourseStartLabel(second)
                }",
            )
            views.setTextColor(R.id.exam_next_date_1, palette.textTertiary)
            views.setTextViewText(R.id.exam_next_pill_1, secondCountdown.label)
            ThudoWidgetUiHelper.applyPillStyle(
                views,
                R.id.exam_next_pill_1,
                secondCountdown.tone,
                palette,
            )
        } else {
            views.setViewVisibility(R.id.exam_next_row_1, View.GONE)
        }

        return views
    }
}
