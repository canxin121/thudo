package io.github.canxin121.thudo.widget

import android.content.Context
import android.view.View
import android.widget.RemoteViews
import io.github.canxin121.thudo.R
import java.util.Locale

class ThudoTunetWidgetProvider : ThudoBaseWidgetProvider() {

    companion object {
        private const val TUNET_LOW_BALANCE_YUAN = 10.0
    }

    override fun buildViews(
        context: Context,
        snapshot: ThudoWidgetSnapshot?,
        nowMs: Long,
        isCompact: Boolean,
        minWidthDp: Int,
        minHeightDp: Int,
    ): RemoteViews {
        val views = RemoteViews(context.packageName, R.layout.widget_thudo_tunet)
        val config = snapshot?.config ?: ThudoWidgetConfig()
        val palette = ThudoWidgetUiHelper.applyRootTheme(views, context, config, isCompact)
        ThudoWidgetUiHelper.bindRefreshButton(views, context, ThudoWidgetUiHelper.SCOPE_TUNET)

        if (snapshot == null || !snapshot.isAuthenticated) {
            ThudoWidgetUiHelper.bindAuthRequiredState(views, context, snapshot, palette)
            return views
        }

        ThudoWidgetUiHelper.bindRootOpen(views, context, ThudoWidgetUiHelper.TARGET_TUNET)

        val tunet = snapshot.tunet
        ThudoWidgetUiHelper.bindFreshness(
            views = views,
            context = context,
            fetchedAtMs = tunet?.fetchedAtMs ?: snapshot.generatedAtMs,
            staleAfterSec = tunet?.staleAfterSec ?: 3600L,
            nowMs = nowMs,
            config = config,
            palette = palette,
            isCompact = isCompact,
        )

        if (tunet == null || (tunet.usedGb == null && tunet.balanceYuan == null)) {
            ThudoWidgetUiHelper.bindHeaderBadge(views, null, palette, isCompact)
            ThudoWidgetUiHelper.bindEmptyState(
                views = views,
                context = context,
                title = context.getString(R.string.widget_tunet_empty),
                subtitle = context.getString(R.string.widget_tunet_empty_sub),
                target = ThudoWidgetUiHelper.TARGET_TUNET,
                palette = palette,
            )
            return views
        }

        val devices = tunet.onlineDevices
        ThudoWidgetUiHelper.bindHeaderBadge(
            views = views,
            text = if (devices != null) "${devices} 台在线" else null,
            palette = palette,
            isCompact = isCompact,
        )

        ThudoWidgetUiHelper.showContent(views)

        val usedGb = tunet.usedGb
        val quotaGb = tunet.freeQuotaGb
        val isOverQuota = usedGb != null && quotaGb != null && quotaGb > 0.0 && usedGb > quotaGb
        val isLowBalance = tunet.balanceYuan != null && tunet.balanceYuan < TUNET_LOW_BALANCE_YUAN

        val usedText = if (usedGb != null) {
            String.format(Locale.US, "%.1f GB", usedGb)
        } else {
            "-- GB"
        }
        views.setTextViewText(R.id.tunet_used_value, usedText)
        views.setTextColor(
            R.id.tunet_used_value,
            if (isOverQuota) palette.dangerColor else palette.textPrimary,
        )

        if (quotaGb != null && quotaGb > 0.0) {
            views.setViewVisibility(R.id.tunet_quota_text, View.VISIBLE)
            views.setTextViewText(
                R.id.tunet_quota_text,
                String.format(Locale.US, "/ %.0fG", quotaGb),
            )
            views.setTextColor(R.id.tunet_quota_text, palette.textSecondary)
        } else {
            views.setViewVisibility(R.id.tunet_quota_text, View.GONE)
        }

        val usageRatio = if (usedGb != null && quotaGb != null && quotaGb > 0.0) {
            (usedGb / quotaGb).toFloat().coerceIn(0f, 1f)
        } else {
            0f
        }
        val gaugeColor = when {
            isOverQuota -> palette.dangerColor
            usageRatio >= 0.85f -> palette.warningColor
            else -> palette.accentColor
        }

        val gaugeBitmap = ThudoWidgetCanvasRenderer.renderArcGaugeBitmap(
            context = context,
            progress = usageRatio,
            sweepDegrees = 180f,
            widthDp = 76f,
            heightDp = 44f,
            strokeDp = 7f,
            fillColor = gaugeColor,
            trackColor = palette.borderColor,
        )
        views.setImageViewBitmap(R.id.tunet_gauge_image, gaugeBitmap)

        val barBitmap = ThudoWidgetCanvasRenderer.renderProgressBarBitmap(
            context = context,
            progress = usageRatio,
            fillColor = gaugeColor,
            trackColor = palette.borderColor,
            widthDp = if (isCompact) 140f else 220f,
            heightDp = 5f,
        )
        views.setImageViewBitmap(R.id.tunet_bar_image, barBitmap)
        views.setViewVisibility(R.id.tunet_progress_bar, View.GONE)

        val balanceFormatted = ThudoWidgetUiHelper.formatTunetBalance(
            tunet.balanceYuan,
            config.hideSensitiveAmounts,
        )
        views.setTextViewText(R.id.tunet_balance_text, "余额 $balanceFormatted")
        views.setTextColor(
            R.id.tunet_balance_text,
            if (isLowBalance) palette.dangerColor else palette.textSecondary,
        )

        // Show warning pill even when hideSensitiveAmounts is true!
        when {
            isOverQuota -> {
                views.setViewVisibility(R.id.tunet_status_pill, View.VISIBLE)
                views.setTextViewText(
                    R.id.tunet_status_pill,
                    context.getString(R.string.widget_tunet_over_quota),
                )
                ThudoWidgetUiHelper.applyPillStyle(
                    views,
                    R.id.tunet_status_pill,
                    ThudoWidgetUiHelper.BadgeTone.DANGER,
                    palette,
                )
            }
            isLowBalance -> {
                views.setViewVisibility(R.id.tunet_status_pill, View.VISIBLE)
                views.setTextViewText(
                    R.id.tunet_status_pill,
                    context.getString(R.string.widget_tunet_low_balance),
                )
                ThudoWidgetUiHelper.applyPillStyle(
                    views,
                    R.id.tunet_status_pill,
                    ThudoWidgetUiHelper.BadgeTone.WARNING,
                    palette,
                )
            }
            devices != null && isCompact -> {
                views.setViewVisibility(R.id.tunet_status_pill, View.VISIBLE)
                views.setTextViewText(R.id.tunet_status_pill, "${devices}台")
                ThudoWidgetUiHelper.applyPillStyle(
                    views,
                    R.id.tunet_status_pill,
                    ThudoWidgetUiHelper.BadgeTone.NEUTRAL,
                    palette,
                )
            }
            else -> {
                views.setViewVisibility(R.id.tunet_status_pill, View.GONE)
            }
        }

        return views
    }
}
