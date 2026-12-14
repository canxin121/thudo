package io.github.canxin121.thudo.widget

import android.content.Context
import android.view.View
import android.widget.RemoteViews
import io.github.canxin121.thudo.R

class ThudoOverviewWidgetProvider : ThudoBaseWidgetProvider() {

    override fun buildViews(
        context: Context,
        snapshot: ThudoWidgetSnapshot?,
        nowMs: Long,
        isCompact: Boolean,
        minWidthDp: Int,
        minHeightDp: Int,
    ): RemoteViews {
        val views = RemoteViews(context.packageName, R.layout.widget_thudo_overview)
        val config = snapshot?.config ?: ThudoWidgetConfig()
        val palette = ThudoWidgetUiHelper.applyRootTheme(views, context, config, isCompact)
        ThudoWidgetUiHelper.bindRefreshButton(views, context, ThudoWidgetUiHelper.SCOPE_ALL)

        if (snapshot == null || !snapshot.isAuthenticated) {
            ThudoWidgetUiHelper.bindAuthRequiredState(views, context, snapshot, palette)
            return views
        }

        ThudoWidgetUiHelper.bindRootOpen(views, context, ThudoWidgetUiHelper.TARGET_OVERVIEW)
        ThudoWidgetUiHelper.bindHeaderBadge(
            views,
            ThudoWidgetUiHelper.formatWeekBadge(snapshot),
            palette,
            isCompact,
        )

        val schedule = snapshot.schedule
        val todos = snapshot.todos

        val scheduleFetched = schedule?.fetchedAtMs ?: 0L
        val todosFetched = todos?.fetchedAtMs ?: 0L
        val (effectiveFetched, effectiveStaleSec) = when {
            scheduleFetched > 0L && todosFetched > 0L -> {
                if (scheduleFetched <= todosFetched) {
                    scheduleFetched to (schedule?.staleAfterSec ?: 0L)
                } else {
                    todosFetched to (todos?.staleAfterSec ?: 0L)
                }
            }
            scheduleFetched > 0L -> scheduleFetched to (schedule?.staleAfterSec ?: 0L)
            todosFetched > 0L -> todosFetched to (todos?.staleAfterSec ?: 0L)
            else -> snapshot.generatedAtMs to 0L
        }
        ThudoWidgetUiHelper.bindFreshness(
            views = views,
            context = context,
            fetchedAtMs = effectiveFetched,
            staleAfterSec = effectiveStaleSec,
            nowMs = nowMs,
            config = config,
            palette = palette,
            isCompact = isCompact,
        )

        ThudoWidgetUiHelper.showContent(views)

        // Top section: Next Course (deep-links to schedule)
        views.setInt(R.id.overview_course_section, "setBackgroundResource", palette.innerCardBgRes)
        views.setOnClickPendingIntent(
            R.id.overview_course_section,
            ThudoWidgetUiHelper.openAppPendingIntent(context, ThudoWidgetUiHelper.TARGET_SCHEDULE),
        )
        val allEvents = schedule?.events.orEmpty()
        val remainingToday = ThudoWidgetUiHelper.filterRemainingTodayEvents(allEvents, nowMs)
        val tomorrowFirst = if (remainingToday.isEmpty() && config.showTomorrowPreview) {
            ThudoWidgetUiHelper.filterTomorrowEvents(allEvents, nowMs).firstOrNull()
        } else {
            null
        }
        val isTomorrow = remainingToday.isEmpty() && tomorrowFirst != null
        val nextCourse = remainingToday.firstOrNull() ?: tomorrowFirst

        if (nextCourse != null) {
            val isOngoing = !isTomorrow && nextCourse.startsAtMs <= nowMs && nowMs < nextCourse.endsAtMs
            ThudoWidgetUiHelper.applyBarColor(
                views,
                R.id.overview_course_bar,
                ThudoWidgetUiHelper.parseAccentColor(palette, nextCourse.accentHex),
            )
            views.setTextViewText(R.id.overview_course_title, nextCourse.title)
            views.setTextColor(R.id.overview_course_title, palette.textPrimary)

            val timeRange = ThudoWidgetUiHelper.formatCourseTimeRange(nextCourse)
            val showLoc = config.showCourseLocation && nextCourse.location.isNotBlank() && !isCompact
            val meta = if (showLoc) "$timeRange · ${nextCourse.location}" else timeRange
            views.setViewVisibility(R.id.overview_course_meta, View.VISIBLE)
            views.setTextViewText(R.id.overview_course_meta, meta)
            views.setTextColor(R.id.overview_course_meta, palette.textSecondary)

            if (isCompact) {
                views.setViewVisibility(R.id.overview_course_pill, View.GONE)
            } else {
                views.setViewVisibility(R.id.overview_course_pill, View.VISIBLE)
                when {
                    isTomorrow -> {
                        views.setTextViewText(
                            R.id.overview_course_pill,
                            context.getString(R.string.widget_tomorrow_preview_badge),
                        )
                        ThudoWidgetUiHelper.applyPillStyle(
                            views,
                            R.id.overview_course_pill,
                            ThudoWidgetUiHelper.BadgeTone.ACCENT,
                            palette,
                        )
                    }
                    isOngoing -> {
                        views.setTextViewText(
                            R.id.overview_course_pill,
                            context.getString(R.string.widget_ongoing),
                        )
                        ThudoWidgetUiHelper.applyPillStyle(
                            views,
                            R.id.overview_course_pill,
                            ThudoWidgetUiHelper.BadgeTone.SUCCESS,
                            palette,
                        )
                    }
                    else -> {
                        views.setTextViewText(
                            R.id.overview_course_pill,
                            ThudoWidgetUiHelper.formatCourseCountdown(nextCourse.startsAtMs, nowMs),
                        )
                        ThudoWidgetUiHelper.applyPillStyle(
                            views,
                            R.id.overview_course_pill,
                            ThudoWidgetUiHelper.BadgeTone.ACCENT,
                            palette,
                        )
                    }
                }
            }
        } else {
            ThudoWidgetUiHelper.applyBarColor(views, R.id.overview_course_bar, palette.borderColor)
            views.setTextViewText(
                R.id.overview_course_title,
                context.getString(R.string.widget_overview_next_empty),
            )
            views.setTextColor(R.id.overview_course_title, palette.textPrimary)
            views.setViewVisibility(R.id.overview_course_meta, View.VISIBLE)
            views.setTextViewText(
                R.id.overview_course_meta,
                context.getString(R.string.widget_schedule_empty_sub),
            )
            views.setTextColor(R.id.overview_course_meta, palette.textSecondary)
            views.setViewVisibility(R.id.overview_course_pill, View.GONE)
        }

        // Bottom section: Top 2 Upcoming DDLs (1 in compact 2x2)
        views.setOnClickPendingIntent(
            R.id.overview_todo_section,
            ThudoWidgetUiHelper.openAppPendingIntent(context, ThudoWidgetUiHelper.TARGET_TODOS),
        )
        views.setTextColor(R.id.overview_ddl_heading, palette.textSecondary)
        val upcomingTodos = ThudoWidgetUiHelper.filterUpcomingTodos(todos?.items.orEmpty(), nowMs)
        val pendingCount = ThudoWidgetUiHelper.resolveUpcomingTodoCount(todos, nowMs)
        views.setTextViewText(
            R.id.overview_todo_count,
            if (pendingCount > 0) "共 ${pendingCount} 项" else "",
        )
        views.setTextColor(R.id.overview_todo_count, palette.textTertiary)

        if (upcomingTodos.isEmpty()) {
            views.setViewVisibility(R.id.overview_todo_empty, View.VISIBLE)
            views.setTextColor(R.id.overview_todo_empty, palette.textTertiary)
            views.setViewVisibility(R.id.overview_todo_row_1, View.GONE)
            views.setViewVisibility(R.id.overview_todo_row_2, View.GONE)
        } else {
            views.setViewVisibility(R.id.overview_todo_empty, View.GONE)
            bindOverviewTodoRow(
                views = views,
                item = upcomingTodos.getOrNull(0),
                nowMs = nowMs,
                config = config,
                palette = palette,
                rowId = R.id.overview_todo_row_1,
                barId = R.id.overview_todo_bar_1,
                titleId = R.id.overview_todo_title_1,
                pillId = R.id.overview_todo_pill_1,
            )
            bindOverviewTodoRow(
                views = views,
                item = if (isCompact) null else upcomingTodos.getOrNull(1),
                nowMs = nowMs,
                config = config,
                palette = palette,
                rowId = R.id.overview_todo_row_2,
                barId = R.id.overview_todo_bar_2,
                titleId = R.id.overview_todo_title_2,
                pillId = R.id.overview_todo_pill_2,
            )
        }

        return views
    }

    private fun bindOverviewTodoRow(
        views: RemoteViews,
        item: TodoItem?,
        nowMs: Long,
        config: ThudoWidgetConfig,
        palette: ThudoWidgetUiHelper.ResolvedPalette,
        rowId: Int,
        barId: Int,
        titleId: Int,
        pillId: Int,
    ) {
        if (item == null) {
            views.setViewVisibility(rowId, View.GONE)
            return
        }
        views.setViewVisibility(rowId, View.VISIBLE)
        val countdown = ThudoWidgetUiHelper.formatTodoCountdown(item, nowMs, config.ddlUrgentHours)
        ThudoWidgetUiHelper.applyBarColor(
            views,
            barId,
            ThudoWidgetUiHelper.toneColor(palette, countdown.tone),
        )
        views.setTextViewText(titleId, item.title)
        views.setTextColor(titleId, palette.textPrimary)
        views.setTextViewText(pillId, countdown.label)
        ThudoWidgetUiHelper.applyPillStyle(views, pillId, countdown.tone, palette)
    }
}
