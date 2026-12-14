package io.github.canxin121.thudo.widget

import android.app.PendingIntent
import android.content.Context
import android.content.res.Configuration
import android.graphics.Color
import android.net.Uri
import android.util.TypedValue
import android.view.View
import android.widget.RemoteViews
import com.widgetskit.widgets_kit.WidgetsKitBackgroundIntent
import com.widgetskit.widgets_kit.WidgetsKitLaunchIntent
import io.github.canxin121.thudo.MainActivity
import io.github.canxin121.thudo.R
import java.text.SimpleDateFormat
import java.util.Calendar
import java.util.Date
import java.util.Locale
import kotlin.math.max

object ThudoWidgetUiHelper {

    const val TARGET_SCHEDULE = "schedule"
    const val TARGET_TODOS = "todos"
    const val TARGET_CAMPUS_STATUS = "campus_status"
    const val TARGET_OVERVIEW = "overview"
    const val TARGET_AUTH = "auth"
    const val TARGET_EXAM = "exam"
    const val TARGET_CALENDAR = "calendar"
    const val TARGET_LAUNDRY = "laundry"
    const val TARGET_TUNET = "tunet"
    const val TARGET_LEARN = "learn"
    const val TARGET_LIBRARY = "library"
    const val TARGET_CLASSROOMS = "classrooms"
    const val TARGET_CAMPUS_CARD = "campus_card"
    const val TARGET_ELECTRICITY = "electricity"

    const val SCOPE_ALL = "all"
    const val SCOPE_SCHEDULE = "schedule"
    const val SCOPE_TODOS = "todos"
    const val SCOPE_CAMPUS_STATUS = "campus_status"
    const val SCOPE_EXAM = "exam"
    const val SCOPE_LAUNDRY = "laundry"
    const val SCOPE_TUNET = "tunet"
    const val SCOPE_LEARN_UPDATES = "learn_updates"

    const val COMPACT_WIDTH_THRESHOLD_DP = 175

    private const val MINUTE_MS = 60_000L
    private const val HOUR_MS = 3_600_000L
    const val DAY_MS = 86_400_000L

    enum class BadgeTone {
        ACCENT,
        SUCCESS,
        WARNING,
        DANGER,
        NEUTRAL,
    }

    data class TodoCountdown(
        val label: String,
        val tone: BadgeTone,
    )

    data class ExamCountdown(
        val label: String,
        val tone: BadgeTone,
    )

    data class ResolvedPalette(
        val isPurple: Boolean,
        val isDarkEffective: Boolean,
        val cardBgRes: Int,
        val innerCardBgRes: Int,
        val innerCardWarningBgRes: Int,
        val refreshBgRes: Int,
        val textPrimary: Int,
        val textSecondary: Int,
        val textTertiary: Int,
        val accentColor: Int,
        val successColor: Int,
        val warningColor: Int,
        val dangerColor: Int,
        val iconMutedColor: Int,
        val borderColor: Int,
        val pillAccentBg: Int,
        val pillSuccessBg: Int,
        val pillWarningBg: Int,
        val pillDangerBg: Int,
        val pillNeutralBg: Int,
        val progressNormalRes: Int,
    )

    fun isSystemNightMode(context: Context): Boolean {
        val uiMode = context.resources.configuration.uiMode and Configuration.UI_MODE_NIGHT_MASK
        return uiMode == Configuration.UI_MODE_NIGHT_YES
    }

    fun resolveAccentColor(preset: String, isDark: Boolean, isPurple: Boolean): Int {
        if (isPurple) {
            return when (preset) {
                ThudoWidgetConfig.ACCENT_CYAN -> Color.parseColor("#9CE8FF")
                ThudoWidgetConfig.ACCENT_GREEN -> Color.parseColor("#8BF0BF")
                ThudoWidgetConfig.ACCENT_AMBER -> Color.parseColor("#FFD28A")
                ThudoWidgetConfig.ACCENT_SLATE -> Color.parseColor("#E0D8EE")
                else -> Color.parseColor("#F3D5FF")
            }
        }
        return when (preset) {
            ThudoWidgetConfig.ACCENT_CYAN ->
                Color.parseColor(if (isDark) "#7DD8F5" else "#006A83")
            ThudoWidgetConfig.ACCENT_GREEN ->
                Color.parseColor(if (isDark) "#62D9A3" else "#187A55")
            ThudoWidgetConfig.ACCENT_AMBER ->
                Color.parseColor(if (isDark) "#F4BA68" else "#B4690E")
            ThudoWidgetConfig.ACCENT_SLATE ->
                Color.parseColor(if (isDark) "#B8B2C6" else "#3F3B4A")
            else ->
                Color.parseColor(if (isDark) "#C77DDB" else "#6A1B7A")
        }
    }

    fun resolvePalette(context: Context, config: ThudoWidgetConfig): ResolvedPalette {
        val systemDark = isSystemNightMode(context)
        val opacity = config.backgroundOpacity
        return when (config.themeStyle) {
            ThudoWidgetConfig.THEME_TSINGHUA_PURPLE -> {
                val cardBg = when (opacity) {
                    80 -> R.drawable.widget_thudo_card_bg_purple_80
                    90 -> R.drawable.widget_thudo_card_bg_purple_90
                    else -> R.drawable.widget_thudo_card_bg_purple_100
                }
                ResolvedPalette(
                    isPurple = true,
                    isDarkEffective = true,
                    cardBgRes = cardBg,
                    innerCardBgRes = R.drawable.widget_thudo_inner_card_purple,
                    innerCardWarningBgRes = R.drawable.widget_thudo_inner_card_warning_purple,
                    refreshBgRes = R.drawable.widget_thudo_refresh_bg_purple,
                    textPrimary = Color.WHITE,
                    textSecondary = Color.parseColor("#EADCF2"),
                    textTertiary = Color.parseColor("#CBB5DA"),
                    accentColor = resolveAccentColor(config.accentPreset, isDark = true, isPurple = true),
                    successColor = Color.parseColor("#8BF0BF"),
                    warningColor = Color.parseColor("#FFD28A"),
                    dangerColor = Color.parseColor("#FFB4AB"),
                    iconMutedColor = Color.parseColor("#EADCF2"),
                    borderColor = Color.parseColor("#66FFFFFF"),
                    pillAccentBg = R.drawable.widget_thudo_pill_purple_accent,
                    pillSuccessBg = R.drawable.widget_thudo_pill_purple_success,
                    pillWarningBg = R.drawable.widget_thudo_pill_purple_warning,
                    pillDangerBg = R.drawable.widget_thudo_pill_purple_danger,
                    pillNeutralBg = R.drawable.widget_thudo_pill_purple_neutral,
                    progressNormalRes = R.drawable.widget_thudo_progress_bar_purple,
                )
            }
            ThudoWidgetConfig.THEME_LIGHT -> {
                val cardBg = when (opacity) {
                    80 -> R.drawable.widget_thudo_card_bg_light_80
                    90 -> R.drawable.widget_thudo_card_bg_light_90
                    else -> R.drawable.widget_thudo_card_bg_light_100
                }
                ResolvedPalette(
                    isPurple = false,
                    isDarkEffective = false,
                    cardBgRes = cardBg,
                    innerCardBgRes = R.drawable.widget_thudo_inner_card_light,
                    innerCardWarningBgRes = R.drawable.widget_thudo_inner_card_warning_light,
                    refreshBgRes = R.drawable.widget_thudo_refresh_bg_light,
                    textPrimary = Color.parseColor("#1A1620"),
                    textSecondary = Color.parseColor("#6A6178"),
                    textTertiary = Color.parseColor("#8E859C"),
                    accentColor = resolveAccentColor(config.accentPreset, isDark = false, isPurple = false),
                    successColor = Color.parseColor("#187A55"),
                    warningColor = Color.parseColor("#9A5F00"),
                    dangerColor = Color.parseColor("#B3261E"),
                    iconMutedColor = Color.parseColor("#7A7188"),
                    borderColor = Color.parseColor("#E3DDE9"),
                    pillAccentBg = R.drawable.widget_thudo_pill_light_accent,
                    pillSuccessBg = R.drawable.widget_thudo_pill_light_success,
                    pillWarningBg = R.drawable.widget_thudo_pill_light_warning,
                    pillDangerBg = R.drawable.widget_thudo_pill_light_danger,
                    pillNeutralBg = R.drawable.widget_thudo_pill_light_neutral,
                    progressNormalRes = R.drawable.widget_thudo_progress_bar,
                )
            }
            ThudoWidgetConfig.THEME_DARK -> {
                val cardBg = when (opacity) {
                    80 -> R.drawable.widget_thudo_card_bg_dark_80
                    90 -> R.drawable.widget_thudo_card_bg_dark_90
                    else -> R.drawable.widget_thudo_card_bg_dark_100
                }
                ResolvedPalette(
                    isPurple = false,
                    isDarkEffective = true,
                    cardBgRes = cardBg,
                    innerCardBgRes = R.drawable.widget_thudo_inner_card_dark,
                    innerCardWarningBgRes = R.drawable.widget_thudo_inner_card_warning_dark,
                    refreshBgRes = R.drawable.widget_thudo_refresh_bg_dark,
                    textPrimary = Color.parseColor("#F4F1F8"),
                    textSecondary = Color.parseColor("#ABA3B8"),
                    textTertiary = Color.parseColor("#827A90"),
                    accentColor = resolveAccentColor(config.accentPreset, isDark = true, isPurple = false),
                    successColor = Color.parseColor("#62D9A3"),
                    warningColor = Color.parseColor("#F4BA68"),
                    dangerColor = Color.parseColor("#FFB4AB"),
                    iconMutedColor = Color.parseColor("#9D95AA"),
                    borderColor = Color.parseColor("#3E384B"),
                    pillAccentBg = R.drawable.widget_thudo_pill_dark_accent,
                    pillSuccessBg = R.drawable.widget_thudo_pill_dark_success,
                    pillWarningBg = R.drawable.widget_thudo_pill_dark_warning,
                    pillDangerBg = R.drawable.widget_thudo_pill_dark_danger,
                    pillNeutralBg = R.drawable.widget_thudo_pill_dark_neutral,
                    progressNormalRes = R.drawable.widget_thudo_progress_bar,
                )
            }
            ThudoWidgetConfig.THEME_HIGH_CONTRAST -> {
                val cardBg = when (opacity) {
                    80 -> R.drawable.widget_thudo_card_bg_hc_80
                    90 -> R.drawable.widget_thudo_card_bg_hc_90
                    else -> R.drawable.widget_thudo_card_bg_hc_100
                }
                ResolvedPalette(
                    isPurple = false,
                    isDarkEffective = systemDark,
                    cardBgRes = cardBg,
                    innerCardBgRes = R.drawable.widget_thudo_inner_card_hc,
                    innerCardWarningBgRes = R.drawable.widget_thudo_inner_card_warning_hc,
                    refreshBgRes = R.drawable.widget_thudo_refresh_bg_hc,
                    textPrimary = if (systemDark) Color.WHITE else Color.BLACK,
                    textSecondary = if (systemDark) Color.parseColor("#E0E0E0") else Color.parseColor("#222222"),
                    textTertiary = if (systemDark) Color.parseColor("#BDBDBD") else Color.parseColor("#444444"),
                    accentColor = resolveAccentColor(config.accentPreset, isDark = systemDark, isPurple = false),
                    successColor = context.getColor(R.color.widget_success),
                    warningColor = context.getColor(R.color.widget_warning),
                    dangerColor = context.getColor(R.color.widget_danger),
                    iconMutedColor = if (systemDark) Color.WHITE else Color.BLACK,
                    borderColor = if (systemDark) Color.WHITE else Color.BLACK,
                    pillAccentBg = R.drawable.widget_thudo_pill_accent,
                    pillSuccessBg = R.drawable.widget_thudo_pill_success,
                    pillWarningBg = R.drawable.widget_thudo_pill_warning,
                    pillDangerBg = R.drawable.widget_thudo_pill_danger,
                    pillNeutralBg = R.drawable.widget_thudo_pill_neutral,
                    progressNormalRes = R.drawable.widget_thudo_progress_bar,
                )
            }
            else -> {
                val cardBg = when (opacity) {
                    80 -> R.drawable.widget_thudo_card_bg_80
                    90 -> R.drawable.widget_thudo_card_bg_90
                    else -> R.drawable.widget_thudo_card_bg
                }
                ResolvedPalette(
                    isPurple = false,
                    isDarkEffective = systemDark,
                    cardBgRes = cardBg,
                    innerCardBgRes = R.drawable.widget_thudo_inner_card,
                    innerCardWarningBgRes = R.drawable.widget_thudo_inner_card_warning,
                    refreshBgRes = R.drawable.widget_thudo_refresh_bg,
                    textPrimary = context.getColor(R.color.widget_text_primary),
                    textSecondary = context.getColor(R.color.widget_text_secondary),
                    textTertiary = context.getColor(R.color.widget_text_tertiary),
                    accentColor = resolveAccentColor(config.accentPreset, isDark = systemDark, isPurple = false),
                    successColor = context.getColor(R.color.widget_success),
                    warningColor = context.getColor(R.color.widget_warning),
                    dangerColor = context.getColor(R.color.widget_danger),
                    iconMutedColor = context.getColor(R.color.widget_icon_muted),
                    borderColor = context.getColor(R.color.widget_border),
                    pillAccentBg = R.drawable.widget_thudo_pill_accent,
                    pillSuccessBg = R.drawable.widget_thudo_pill_success,
                    pillWarningBg = R.drawable.widget_thudo_pill_warning,
                    pillDangerBg = R.drawable.widget_thudo_pill_danger,
                    pillNeutralBg = R.drawable.widget_thudo_pill_neutral,
                    progressNormalRes = R.drawable.widget_thudo_progress_bar,
                )
            }
        }
    }

    fun dpToPx(context: Context, dp: Float): Int {
        return TypedValue.applyDimension(
            TypedValue.COMPLEX_UNIT_DIP,
            dp,
            context.resources.displayMetrics,
        ).toInt()
    }

    fun applyRootTheme(
        views: RemoteViews,
        context: Context,
        config: ThudoWidgetConfig,
        isCompact: Boolean,
        hasHeader: Boolean = true,
    ): ResolvedPalette {
        val palette = resolvePalette(context, config)
        views.setInt(R.id.widget_root, "setBackgroundResource", palette.cardBgRes)

        val padDp = when {
            isCompact -> 10f
            config.density == ThudoWidgetConfig.DENSITY_COMPACT -> 11f
            config.density == ThudoWidgetConfig.DENSITY_RELAXED -> 16f
            else -> 14f
        }
        val padPx = dpToPx(context, padDp)
        views.setViewPadding(R.id.widget_root, padPx, padPx, padPx, padPx)

        if (hasHeader) {
            applyBarColor(views, R.id.widget_header_bar, palette.accentColor)
            views.setTextColor(R.id.widget_title, palette.textPrimary)
            views.setInt(R.id.widget_refresh_btn, "setBackgroundResource", palette.refreshBgRes)
            views.setInt(R.id.widget_refresh_btn, "setColorFilter", palette.iconMutedColor)
            views.setViewVisibility(
                R.id.widget_refresh_btn,
                if (config.showRefreshButton) View.VISIBLE else View.GONE,
            )
            views.setInt(R.id.widget_state_container, "setBackgroundResource", palette.innerCardBgRes)
            views.setTextColor(R.id.widget_state_title, palette.textPrimary)
            views.setTextColor(R.id.widget_state_subtitle, palette.textSecondary)
        }
        return palette
    }

    fun openAppPendingIntent(context: Context, target: String): PendingIntent {
        val uri = Uri.parse("thudo://widget/open?target=$target")
        return WidgetsKitLaunchIntent.getActivity(context, MainActivity::class.java, uri)
    }

    fun refreshPendingIntent(context: Context, scope: String = SCOPE_ALL): PendingIntent {
        val uri = Uri.parse("thudo://widget/refresh?scope=$scope")
        return WidgetsKitBackgroundIntent.getBroadcast(context, uri)
    }

    fun bindRefreshButton(views: RemoteViews, context: Context, scope: String) {
        views.setOnClickPendingIntent(R.id.widget_refresh_btn, refreshPendingIntent(context, scope))
    }

    fun bindRootOpen(views: RemoteViews, context: Context, target: String) {
        views.setOnClickPendingIntent(R.id.widget_root, openAppPendingIntent(context, target))
    }

    fun bindFreshness(
        views: RemoteViews,
        context: Context,
        fetchedAtMs: Long,
        staleAfterSec: Long,
        nowMs: Long,
        config: ThudoWidgetConfig,
        palette: ResolvedPalette,
        isCompact: Boolean = false,
    ) {
        if (!config.showSyncTimestamp || isCompact) {
            views.setViewVisibility(R.id.widget_freshness, View.GONE)
            return
        }
        views.setViewVisibility(R.id.widget_freshness, View.VISIBLE)
        if (fetchedAtMs <= 0L) {
            views.setTextViewText(R.id.widget_freshness, context.getString(R.string.widget_pending_sync))
            views.setTextColor(R.id.widget_freshness, palette.textTertiary)
            return
        }
        val isStale = staleAfterSec > 0L && nowMs > fetchedAtMs + staleAfterSec * 1000L
        if (isStale) {
            views.setTextViewText(R.id.widget_freshness, context.getString(R.string.widget_stale_hint))
            views.setTextColor(R.id.widget_freshness, palette.warningColor)
        } else {
            views.setTextViewText(R.id.widget_freshness, formatRelativePast(fetchedAtMs, nowMs))
            views.setTextColor(R.id.widget_freshness, palette.textTertiary)
        }
    }

    fun bindHeaderBadge(
        views: RemoteViews,
        text: String?,
        palette: ResolvedPalette,
        isCompact: Boolean = false,
        tone: BadgeTone = BadgeTone.ACCENT,
    ) {
        if (text.isNullOrBlank() || isCompact) {
            views.setViewVisibility(R.id.widget_badge, View.GONE)
        } else {
            views.setViewVisibility(R.id.widget_badge, View.VISIBLE)
            views.setTextViewText(R.id.widget_badge, text)
            applyPillStyle(views, R.id.widget_badge, tone, palette)
        }
    }

    fun formatWeekBadge(snapshot: ThudoWidgetSnapshot?): String? {
        val week = snapshot?.currentWeek ?: return null
        if (week <= 0) return null
        return "第 ${week} 周"
    }

    fun bindAuthRequiredState(
        views: RemoteViews,
        context: Context,
        snapshot: ThudoWidgetSnapshot?,
        palette: ResolvedPalette,
    ) {
        views.setViewVisibility(R.id.widget_content_container, View.GONE)
        views.setViewVisibility(R.id.widget_state_container, View.VISIBLE)
        views.setViewVisibility(R.id.widget_badge, View.GONE)
        views.setViewVisibility(R.id.widget_freshness, View.GONE)
        views.setImageViewResource(R.id.widget_state_icon, R.drawable.widget_thudo_ic_warning)
        views.setInt(R.id.widget_state_icon, "setColorFilter", palette.warningColor)

        val (titleRes, subtitleRes) = when (snapshot?.authState) {
            ThudoWidgetSnapshot.AUTH_EXPIRED ->
                R.string.widget_state_expired to R.string.widget_state_expired_sub
            ThudoWidgetSnapshot.AUTH_SECOND_FACTOR ->
                R.string.widget_state_second_factor to R.string.widget_state_second_factor_sub
            else ->
                R.string.widget_state_not_signed_in to R.string.widget_state_not_signed_in_sub
        }
        views.setTextViewText(R.id.widget_state_title, context.getString(titleRes))
        views.setTextViewText(R.id.widget_state_subtitle, context.getString(subtitleRes))

        val authIntent = openAppPendingIntent(context, TARGET_AUTH)
        views.setOnClickPendingIntent(R.id.widget_root, authIntent)
        views.setOnClickPendingIntent(R.id.widget_state_container, authIntent)
    }

    fun bindEmptyState(
        views: RemoteViews,
        context: Context,
        title: String,
        subtitle: String,
        target: String,
        palette: ResolvedPalette,
    ) {
        views.setViewVisibility(R.id.widget_content_container, View.GONE)
        views.setViewVisibility(R.id.widget_state_container, View.VISIBLE)
        views.setImageViewResource(R.id.widget_state_icon, R.drawable.widget_thudo_ic_empty)
        views.setInt(R.id.widget_state_icon, "setColorFilter", palette.accentColor)
        views.setTextViewText(R.id.widget_state_title, title)
        views.setTextViewText(R.id.widget_state_subtitle, subtitle)
        views.setOnClickPendingIntent(R.id.widget_state_container, openAppPendingIntent(context, target))
    }

    fun showContent(views: RemoteViews) {
        views.setViewVisibility(R.id.widget_content_container, View.VISIBLE)
        views.setViewVisibility(R.id.widget_state_container, View.GONE)
    }

    fun applyPillStyle(views: RemoteViews, viewId: Int, tone: BadgeTone, palette: ResolvedPalette) {
        val (bgRes, textColor) = when (tone) {
            BadgeTone.ACCENT -> palette.pillAccentBg to palette.accentColor
            BadgeTone.SUCCESS -> palette.pillSuccessBg to palette.successColor
            BadgeTone.WARNING -> palette.pillWarningBg to palette.warningColor
            BadgeTone.DANGER -> palette.pillDangerBg to palette.dangerColor
            BadgeTone.NEUTRAL -> palette.pillNeutralBg to palette.textSecondary
        }
        views.setInt(viewId, "setBackgroundResource", bgRes)
        views.setTextColor(viewId, textColor)
    }

    fun applyBarColor(views: RemoteViews, viewId: Int, color: Int) {
        views.setInt(viewId, "setColorFilter", color)
    }

    fun toneColor(palette: ResolvedPalette, tone: BadgeTone): Int {
        return when (tone) {
            BadgeTone.ACCENT -> palette.accentColor
            BadgeTone.SUCCESS -> palette.successColor
            BadgeTone.WARNING -> palette.warningColor
            BadgeTone.DANGER -> palette.dangerColor
            BadgeTone.NEUTRAL -> palette.textTertiary
        }
    }

    fun parseAccentColor(palette: ResolvedPalette, hex: String?): Int {
        if (!hex.isNullOrBlank()) {
            try {
                val normalized = if (hex.startsWith("#")) hex else "#$hex"
                return Color.parseColor(normalized)
            } catch (_: IllegalArgumentException) {
                // Fall back to resolved theme accent.
            }
        }
        return palette.accentColor
    }

    fun startOfTodayMs(nowMs: Long): Long {
        val cal = Calendar.getInstance()
        cal.timeInMillis = nowMs
        cal.set(Calendar.HOUR_OF_DAY, 0)
        cal.set(Calendar.MINUTE, 0)
        cal.set(Calendar.SECOND, 0)
        cal.set(Calendar.MILLISECOND, 0)
        return cal.timeInMillis
    }

    fun endOfTodayMs(nowMs: Long): Long {
        val cal = Calendar.getInstance()
        cal.timeInMillis = startOfTodayMs(nowMs)
        cal.add(Calendar.DAY_OF_YEAR, 1)
        return cal.timeInMillis
    }

    fun endOfTomorrowMs(nowMs: Long): Long {
        val cal = Calendar.getInstance()
        cal.timeInMillis = endOfTodayMs(nowMs)
        cal.add(Calendar.DAY_OF_YEAR, 1)
        return cal.timeInMillis
    }

    fun filterTodayEvents(
        events: List<ScheduleEventItem>,
        nowMs: Long,
    ): List<ScheduleEventItem> {
        val dayStart = startOfTodayMs(nowMs)
        val dayEnd = endOfTodayMs(nowMs)
        return events
            .filter { it.endsAtMs > dayStart && it.startsAtMs < dayEnd }
            .sortedBy { it.startsAtMs }
    }

    fun filterRemainingTodayEvents(
        events: List<ScheduleEventItem>,
        nowMs: Long,
    ): List<ScheduleEventItem> {
        val dayEnd = endOfTodayMs(nowMs)
        return events
            .filter { it.endsAtMs > nowMs && it.startsAtMs < dayEnd }
            .sortedBy { it.startsAtMs }
    }

    fun filterTomorrowEvents(
        events: List<ScheduleEventItem>,
        nowMs: Long,
    ): List<ScheduleEventItem> {
        val tomorrowStart = endOfTodayMs(nowMs)
        val tomorrowEnd = endOfTomorrowMs(nowMs)
        return events
            .filter { it.endsAtMs > tomorrowStart && it.startsAtMs < tomorrowEnd }
            .sortedBy { it.startsAtMs }
    }

    fun filterUpcomingExams(
        events: List<ScheduleEventItem>,
        nowMs: Long,
    ): List<ScheduleEventItem> {
        return events
            .filter { it.isExam && it.endsAtMs > nowMs }
            .sortedBy { it.startsAtMs }
    }

    fun filterUpcomingTodos(
        items: List<TodoItem>,
        nowMs: Long = System.currentTimeMillis(),
    ): List<TodoItem> {
        return items
            .filter { item ->
                if (item.isCompleted) return@filter false
                val due = item.dueAtMs
                due == null || due <= 0L || due > nowMs
            }
            .sortedWith(
                compareBy<TodoItem> { item ->
                    val due = item.dueAtMs
                    if (due != null && due > 0L) due else Long.MAX_VALUE
                }.thenBy { it.title }
            )
    }

    fun resolveUpcomingTodoCount(
        todos: TodosSection?,
        nowMs: Long = System.currentTimeMillis(),
    ): Int {
        if (todos == null) return 0
        val upcomingCount = filterUpcomingTodos(todos.items, nowMs).size
        val expiredSinceSync = todos.items.count { item ->
            !item.isCompleted && (item.dueAtMs ?: 0L) in 1L..nowMs
        }
        return maxOf(upcomingCount, maxOf(0, todos.pendingCount - expiredSinceSync))
    }

    fun formatCourseTimeRange(event: ScheduleEventItem): String {
        val start = event.startLabel.ifBlank { formatClock(event.startsAtMs) }
        val end = event.endLabel.ifBlank { formatClock(event.endsAtMs) }
        return "$start - $end"
    }

    fun formatCourseStartLabel(event: ScheduleEventItem): String {
        return event.startLabel.ifBlank { formatClock(event.startsAtMs) }
    }

    fun formatCourseCountdown(startsAtMs: Long, nowMs: Long): String {
        val diff = startsAtMs - nowMs
        if (diff <= MINUTE_MS) return "即将开始"
        val totalMinutes = (diff + MINUTE_MS - 1) / MINUTE_MS
        val hours = totalMinutes / 60
        val minutes = totalMinutes % 60
        return when {
            hours <= 0L -> "${minutes}m后"
            minutes == 0L -> "${hours}h后"
            else -> "${hours}h${minutes}m后"
        }
    }

    fun cleanTodoDescription(raw: String): String {
        var text = raw.trim()
        for (prefix in listOf("课程：", "课程:", "所属课程：", "所属课程:")) {
            if (text.startsWith(prefix)) {
                text = text.removePrefix(prefix).trim()
                break
            }
        }
        return text
    }

    fun formatTodoCountdown(
        item: TodoItem,
        nowMs: Long,
        urgentHours: Int = 24,
    ): TodoCountdown {
        val dueAt = item.dueAtMs
        if (dueAt == null || dueAt <= 0L) {
            return TodoCountdown(
                label = item.dueLabel.ifBlank { "待办" },
                tone = BadgeTone.NEUTRAL,
            )
        }
        val diff = dueAt - nowMs
        val urgentMs = max(1, urgentHours).toLong() * HOUR_MS
        if (diff <= 0L) {
            return TodoCountdown("已逾期", BadgeTone.DANGER)
        }
        if (diff < HOUR_MS) {
            val mins = max(1L, (diff + MINUTE_MS - 1) / MINUTE_MS)
            return TodoCountdown("剩${mins}m", BadgeTone.DANGER)
        }
        if (diff < DAY_MS) {
            val totalMins = (diff + MINUTE_MS - 1) / MINUTE_MS
            val hours = totalMins / 60
            val mins = totalMins % 60
            val text = if (mins == 0L) "剩${hours}h" else "剩${hours}h${mins}m"
            val tone = if (diff <= urgentMs) BadgeTone.DANGER else BadgeTone.WARNING
            return TodoCountdown(text, tone)
        }
        val days = (diff + DAY_MS - 1) / DAY_MS
        val tone = when {
            diff <= urgentMs -> BadgeTone.DANGER
            days <= 2L -> BadgeTone.WARNING
            else -> BadgeTone.ACCENT
        }
        return TodoCountdown("剩${days}天", tone)
    }

    fun formatExamCountdown(event: ScheduleEventItem, nowMs: Long): ExamCountdown {
        if (event.startsAtMs <= nowMs && nowMs < event.endsAtMs) {
            return ExamCountdown("进行中", BadgeTone.SUCCESS)
        }
        val todayStart = startOfTodayMs(nowMs)
        val examDayStart = startOfTodayMs(event.startsAtMs)
        val dayDiff = ((examDayStart - todayStart) / DAY_MS).toInt()
        return when {
            dayDiff <= 0 -> ExamCountdown("今天", BadgeTone.DANGER)
            dayDiff == 1 -> ExamCountdown("明天", BadgeTone.DANGER)
            dayDiff <= 3 -> ExamCountdown("D-$dayDiff", BadgeTone.WARNING)
            else -> ExamCountdown("D-$dayDiff", BadgeTone.ACCENT)
        }
    }

    fun formatMonthDay(timestampMs: Long): String {
        val sdf = SimpleDateFormat("M/d", Locale.getDefault())
        return sdf.format(Date(timestampMs))
    }

    fun formatRelativePast(timestampMs: Long, nowMs: Long): String {
        val diff = nowMs - timestampMs
        if (diff < MINUTE_MS) return "刚刚"
        if (diff < HOUR_MS) return "${diff / MINUTE_MS}m前"
        if (diff < DAY_MS) return "${diff / HOUR_MS}h前"
        return "${diff / DAY_MS}天前"
    }

    fun formatClock(timestampMs: Long): String {
        val sdf = SimpleDateFormat("HH:mm", Locale.getDefault())
        return sdf.format(Date(timestampMs))
    }

    fun formatElectricity(remain: Double?, hideSensitive: Boolean = false): String {
        if (hideSensitive) return "•• 度"
        if (remain == null) return "--"
        return String.format(Locale.US, "%.1f 度", remain)
    }

    fun formatCampusCard(balance: Double?, hideSensitive: Boolean = false): String {
        if (hideSensitive) return "¥ •••"
        if (balance == null) return "--"
        return String.format(Locale.US, "¥%.2f", balance)
    }

    fun formatTunetBalance(balance: Double?, hideSensitive: Boolean = false): String {
        if (hideSensitive) return "¥ •••"
        if (balance == null) return "--"
        return String.format(Locale.US, "¥%.2f", balance)
    }

    fun formatCheckInCountdown(deadlineMs: Long, nowMs: Long): String {
        val diff = deadlineMs - nowMs
        if (diff <= MINUTE_MS) return "即将超时"
        val mins = (diff + MINUTE_MS - 1) / MINUTE_MS
        return if (mins < 60L) {
            "签到剩 ${mins}m"
        } else {
            val hours = mins / 60
            val rem = mins % 60
            if (rem == 0L) "签到剩 ${hours}h" else "签到剩 ${hours}h ${rem}m"
        }
    }
}
