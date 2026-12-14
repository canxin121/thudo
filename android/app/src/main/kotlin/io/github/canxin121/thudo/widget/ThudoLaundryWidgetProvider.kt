package io.github.canxin121.thudo.widget

import android.content.Context
import android.view.View
import android.widget.RemoteViews
import io.github.canxin121.thudo.R

class ThudoLaundryWidgetProvider : ThudoBaseWidgetProvider() {

    companion object {
        // Strict 15-minute (900s) TTL so students never walk downstairs to stale washer counts.
        private const val STRICT_LAUNDRY_TTL_SEC = 900L
    }

    override fun buildViews(
        context: Context,
        snapshot: ThudoWidgetSnapshot?,
        nowMs: Long,
        isCompact: Boolean,
        minWidthDp: Int,
        minHeightDp: Int,
    ): RemoteViews {
        val views = RemoteViews(context.packageName, R.layout.widget_thudo_laundry)
        val config = snapshot?.config ?: ThudoWidgetConfig()
        val palette = ThudoWidgetUiHelper.applyRootTheme(views, context, config, isCompact)
        ThudoWidgetUiHelper.bindRefreshButton(views, context, ThudoWidgetUiHelper.SCOPE_LAUNDRY)

        if (snapshot == null || !snapshot.isAuthenticated) {
            ThudoWidgetUiHelper.bindAuthRequiredState(views, context, snapshot, palette)
            return views
        }

        ThudoWidgetUiHelper.bindRootOpen(views, context, ThudoWidgetUiHelper.TARGET_LAUNDRY)

        val laundry = snapshot.laundry
        if (laundry == null || (laundry.totalWashers <= 0 && laundry.totalDryers <= 0)) {
            ThudoWidgetUiHelper.bindHeaderBadge(views, null, palette, isCompact)
            ThudoWidgetUiHelper.bindFreshness(
                views = views,
                context = context,
                fetchedAtMs = laundry?.fetchedAtMs ?: 0L,
                staleAfterSec = STRICT_LAUNDRY_TTL_SEC,
                nowMs = nowMs,
                config = config,
                palette = palette,
                isCompact = isCompact,
            )
            ThudoWidgetUiHelper.bindEmptyState(
                views = views,
                context = context,
                title = context.getString(R.string.widget_laundry_empty),
                subtitle = context.getString(R.string.widget_laundry_empty_sub),
                target = ThudoWidgetUiHelper.TARGET_LAUNDRY,
                palette = palette,
            )
            return views
        }

        val effectiveStaleSec = if (laundry.staleAfterSec in 1L..STRICT_LAUNDRY_TTL_SEC) {
            laundry.staleAfterSec
        } else {
            STRICT_LAUNDRY_TTL_SEC
        }
        val isStale = laundry.fetchedAtMs <= 0L ||
            nowMs > laundry.fetchedAtMs + effectiveStaleSec * 1000L

        ThudoWidgetUiHelper.bindHeaderBadge(
            views = views,
            text = laundry.buildingName,
            palette = palette,
            isCompact = isCompact,
            tone = if (isStale) ThudoWidgetUiHelper.BadgeTone.WARNING else ThudoWidgetUiHelper.BadgeTone.ACCENT,
        )
        ThudoWidgetUiHelper.bindFreshness(
            views = views,
            context = context,
            fetchedAtMs = laundry.fetchedAtMs,
            staleAfterSec = effectiveStaleSec,
            nowMs = nowMs,
            config = config,
            palette = palette,
            isCompact = isCompact,
        )

        ThudoWidgetUiHelper.showContent(views)

        if (isStale) {
            views.setViewVisibility(R.id.laundry_stale_banner, View.VISIBLE)
            views.setTextViewText(
                R.id.laundry_stale_banner,
                context.getString(R.string.widget_laundry_stale_banner),
            )
            ThudoWidgetUiHelper.applyPillStyle(
                views,
                R.id.laundry_stale_banner,
                ThudoWidgetUiHelper.BadgeTone.WARNING,
                palette,
            )
            views.setOnClickPendingIntent(
                R.id.laundry_stale_banner,
                ThudoWidgetUiHelper.refreshPendingIntent(context, ThudoWidgetUiHelper.SCOPE_LAUNDRY),
            )
        } else {
            views.setViewVisibility(R.id.laundry_stale_banner, View.GONE)
        }

        val cardBg = if (isStale) palette.innerCardWarningBgRes else palette.innerCardBgRes
        views.setInt(R.id.laundry_washer_card, "setBackgroundResource", cardBg)
        views.setTextColor(R.id.laundry_washer_label, palette.textSecondary)
        views.setTextViewText(R.id.laundry_washer_value, "${laundry.freeWashers} / ${laundry.totalWashers}")
        val washerColor = when {
            isStale -> palette.warningColor
            laundry.freeWashers > 0 -> palette.successColor
            else -> palette.dangerColor
        }
        views.setTextColor(R.id.laundry_washer_value, washerColor)
        val washerDotsBitmap = ThudoWidgetCanvasRenderer.renderDotMatrixBitmap(
            context = context,
            activeCount = laundry.freeWashers,
            totalCount = laundry.totalWashers,
            activeColor = washerColor,
            inactiveColor = palette.borderColor,
            widthDp = if (isCompact) 128f else 112f,
            heightDp = 18f,
            maxDotsPerRow = 6,
            capThreshold = 12,
        )
        views.setImageViewBitmap(R.id.laundry_washer_dots, washerDotsBitmap)

        if (isCompact) {
            views.setViewVisibility(R.id.laundry_dryer_card, View.GONE)
            views.setViewVisibility(R.id.laundry_footer_hint, View.VISIBLE)
            val compactFooter = buildString {
                if (laundry.totalDryers > 0) {
                    append("烘干机 ${laundry.freeDryers}/${laundry.totalDryers}")
                }
                val soonest = laundry.soonestFreeMinutes
                if (laundry.freeWashers == 0 && soonest != null && soonest > 0) {
                    if (isNotEmpty()) append(" · ")
                    append("约${soonest}分后空")
                }
            }
            if (compactFooter.isNotBlank()) {
                views.setTextViewText(R.id.laundry_footer_hint, compactFooter)
                views.setTextColor(R.id.laundry_footer_hint, palette.textSecondary)
            } else {
                views.setViewVisibility(R.id.laundry_footer_hint, View.GONE)
            }
        } else {
            views.setViewVisibility(R.id.laundry_dryer_card, View.VISIBLE)
            views.setInt(R.id.laundry_dryer_card, "setBackgroundResource", cardBg)
            views.setTextColor(R.id.laundry_dryer_label, palette.textSecondary)
            views.setTextViewText(
                R.id.laundry_dryer_value,
                if (laundry.totalDryers > 0) "${laundry.freeDryers} / ${laundry.totalDryers}" else "--",
            )
            val dryerColor = when {
                isStale -> palette.warningColor
                laundry.freeDryers > 0 -> palette.successColor
                else -> palette.textPrimary
            }
            views.setTextColor(R.id.laundry_dryer_value, dryerColor)
            val dryerDotsBitmap = ThudoWidgetCanvasRenderer.renderDotMatrixBitmap(
                context = context,
                activeCount = laundry.freeDryers,
                totalCount = laundry.totalDryers,
                activeColor = dryerColor,
                inactiveColor = palette.borderColor,
                widthDp = 112f,
                heightDp = 18f,
                maxDotsPerRow = 6,
                capThreshold = 12,
            )
            views.setImageViewBitmap(R.id.laundry_dryer_dots, dryerDotsBitmap)

            val soonest = laundry.soonestFreeMinutes
            if (!isStale && laundry.freeWashers == 0 && soonest != null && soonest > 0) {
                val etaText = if (soonest < 60) "${soonest}m" else {
                    val h = soonest / 60
                    val m = soonest % 60
                    if (m == 0) "${h}h" else "${h}h${m}m"
                }
                views.setViewVisibility(R.id.laundry_footer_hint, View.VISIBLE)
                views.setTextViewText(R.id.laundry_footer_hint, "全部使用中 · 约${etaText}后空闲")
                views.setTextColor(R.id.laundry_footer_hint, palette.warningColor)
            } else {
                views.setViewVisibility(R.id.laundry_footer_hint, View.GONE)
            }
        }

        return views
    }
}
