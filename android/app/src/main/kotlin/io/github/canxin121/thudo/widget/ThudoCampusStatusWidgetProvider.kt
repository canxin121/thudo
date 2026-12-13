package io.github.canxin121.thudo.widget

import android.content.Context
import android.view.View
import android.widget.RemoteViews
import io.github.canxin121.thudo.R
import java.util.Locale

class ThudoCampusStatusWidgetProvider : ThudoBaseWidgetProvider() {

    private data class SlotDisplay(
        val label: String,
        val value: String,
        val updatedText: String?,
        val warningPill: String?,
        val isWarning: Boolean,
        val target: String,
    )

    override fun buildViews(
        context: Context,
        snapshot: ThudoWidgetSnapshot?,
        nowMs: Long,
        isCompact: Boolean,
        minWidthDp: Int,
        minHeightDp: Int,
    ): RemoteViews {
        val views = RemoteViews(context.packageName, R.layout.widget_thudo_campus_status)
        val config = snapshot?.config ?: ThudoWidgetConfig()
        val palette = ThudoWidgetUiHelper.applyRootTheme(views, context, config, isCompact)
        ThudoWidgetUiHelper.bindRefreshButton(views, context, ThudoWidgetUiHelper.SCOPE_CAMPUS_STATUS)

        if (snapshot == null || !snapshot.isAuthenticated) {
            ThudoWidgetUiHelper.bindAuthRequiredState(views, context, snapshot, palette)
            return views
        }

        ThudoWidgetUiHelper.bindRootOpen(views, context, ThudoWidgetUiHelper.TARGET_CAMPUS_STATUS)
        ThudoWidgetUiHelper.bindHeaderBadge(views, null, palette, isCompact)

        val status = snapshot.campusStatus
        ThudoWidgetUiHelper.bindFreshness(
            views = views,
            context = context,
            fetchedAtMs = status?.fetchedAtMs ?: snapshot.generatedAtMs,
            staleAfterSec = status?.staleAfterSec ?: 0L,
            nowMs = nowMs,
            config = config,
            palette = palette,
            isCompact = isCompact,
        )

        ThudoWidgetUiHelper.showContent(views)

        val slots = config.campusStatusSlots
        val showLibrarySlot = slots.contains("library")

        // Active or upcoming library booking banner
        val booking = if (showLibrarySlot) {
            status?.libraryBooking?.takeIf { it.endsAtMs > nowMs }
        } else {
            null
        }
        if (booking != null && !isCompact) {
            views.setViewVisibility(R.id.campus_library_banner, View.VISIBLE)
            views.setInt(R.id.campus_library_banner, "setBackgroundResource", palette.innerCardBgRes)
            views.setOnClickPendingIntent(
                R.id.campus_library_banner,
                ThudoWidgetUiHelper.openAppPendingIntent(context, ThudoWidgetUiHelper.TARGET_LIBRARY),
            )
            views.setTextViewText(R.id.campus_library_title, booking.title)
            views.setTextColor(R.id.campus_library_title, palette.textPrimary)
            val timeRange = "${ThudoWidgetUiHelper.formatClock(booking.startsAtMs)} - ${
                ThudoWidgetUiHelper.formatClock(booking.endsAtMs)
            }"
            val timeMeta = if (booking.status.isNotBlank()) {
                "$timeRange · ${booking.status}"
            } else {
                timeRange
            }
            views.setTextViewText(R.id.campus_library_time, timeMeta)
            views.setTextColor(R.id.campus_library_time, palette.textSecondary)

            val deadline = booking.checkInDeadlineMs
            val (pillText, tone) = when {
                deadline != null && deadline > nowMs ->
                    ThudoWidgetUiHelper.formatCheckInCountdown(deadline, nowMs) to
                        if (deadline - nowMs <= 15 * 60_000L) {
                            ThudoWidgetUiHelper.BadgeTone.DANGER
                        } else {
                            ThudoWidgetUiHelper.BadgeTone.WARNING
                        }
                booking.startsAtMs <= nowMs ->
                    context.getString(R.string.widget_ongoing) to ThudoWidgetUiHelper.BadgeTone.SUCCESS
                else ->
                    ThudoWidgetUiHelper.formatCourseCountdown(booking.startsAtMs, nowMs) to
                        ThudoWidgetUiHelper.BadgeTone.ACCENT
            }
            views.setTextViewText(R.id.campus_library_pill, pillText)
            ThudoWidgetUiHelper.applyPillStyle(views, R.id.campus_library_pill, tone, palette)
            ThudoWidgetUiHelper.applyBarColor(
                views,
                R.id.campus_library_bar,
                ThudoWidgetUiHelper.toneColor(palette, tone),
            )
        } else {
            views.setViewVisibility(R.id.campus_library_banner, View.GONE)
        }

        // Resolve the 2 primary metric slots from config.campusStatusSlots
        val metricKeys = slots.filter { it != "library" }.ifEmpty { listOf("electricity", "campus_card") }
        val slot1Key = metricKeys.getOrElse(0) { "electricity" }
        val slot2Key = metricKeys.getOrElse(1) { if (slot1Key == "campus_card") "electricity" else "campus_card" }

        val slot1 = buildSlotDisplay(context, slot1Key, snapshot, config, nowMs)
        val slot2 = buildSlotDisplay(context, slot2Key, snapshot, config, nowMs)

        // Bind Left Card (Slot 1)
        bindMetricCard(
            views = views,
            context = context,
            slot = slot1,
            palette = palette,
            isCompact = isCompact,
            cardId = R.id.campus_electricity_card,
            labelId = R.id.campus_electricity_label,
            lowPillId = R.id.campus_electricity_low_pill,
            valueId = R.id.campus_electricity_value,
            updatedId = R.id.campus_electricity_updated,
        )

        if (isCompact) {
            // In 2x2 compact mode, hide the right column card to avoid clipping and show a sleek second strip
            views.setViewVisibility(R.id.campus_card_card, View.GONE)
            views.setViewVisibility(R.id.campus_compact_second_row, View.VISIBLE)
            views.setInt(
                R.id.campus_compact_second_row,
                "setBackgroundResource",
                if (slot2.isWarning) palette.innerCardWarningBgRes else palette.innerCardBgRes,
            )
            views.setTextViewText(R.id.campus_compact_second_label, slot2.label)
            views.setTextColor(R.id.campus_compact_second_label, palette.textSecondary)
            views.setTextViewText(R.id.campus_compact_second_value, slot2.value)
            views.setTextColor(
                R.id.campus_compact_second_value,
                if (slot2.isWarning) palette.dangerColor else palette.textPrimary,
            )
            views.setOnClickPendingIntent(
                R.id.campus_compact_second_row,
                ThudoWidgetUiHelper.openAppPendingIntent(context, slot2.target),
            )
        } else {
            views.setViewVisibility(R.id.campus_card_card, View.VISIBLE)
            views.setViewVisibility(R.id.campus_compact_second_row, View.GONE)
            bindMetricCard(
                views = views,
                context = context,
                slot = slot2,
                palette = palette,
                isCompact = false,
                cardId = R.id.campus_card_card,
                labelId = R.id.campus_card_label,
                lowPillId = R.id.campus_card_low_pill,
                valueId = R.id.campus_card_value,
                updatedId = R.id.campus_card_updated,
            )
        }

        return views
    }

    private fun bindMetricCard(
        views: RemoteViews,
        context: Context,
        slot: SlotDisplay,
        palette: ThudoWidgetUiHelper.ResolvedPalette,
        isCompact: Boolean,
        cardId: Int,
        labelId: Int,
        lowPillId: Int,
        valueId: Int,
        updatedId: Int,
    ) {
        views.setOnClickPendingIntent(
            cardId,
            ThudoWidgetUiHelper.openAppPendingIntent(context, slot.target),
        )
        views.setTextViewText(labelId, slot.label)
        views.setTextColor(labelId, palette.textSecondary)
        views.setTextViewText(valueId, slot.value)

        if (slot.isWarning) {
            views.setInt(cardId, "setBackgroundResource", palette.innerCardWarningBgRes)
            views.setTextColor(valueId, palette.dangerColor)
            if (!slot.warningPill.isNullOrBlank()) {
                views.setViewVisibility(lowPillId, View.VISIBLE)
                views.setTextViewText(lowPillId, slot.warningPill)
                ThudoWidgetUiHelper.applyPillStyle(
                    views,
                    lowPillId,
                    ThudoWidgetUiHelper.BadgeTone.DANGER,
                    palette,
                )
            } else {
                views.setViewVisibility(lowPillId, View.GONE)
            }
        } else {
            views.setInt(cardId, "setBackgroundResource", palette.innerCardBgRes)
            views.setTextColor(valueId, palette.textPrimary)
            views.setViewVisibility(lowPillId, View.GONE)
        }

        if (!isCompact && !slot.updatedText.isNullOrBlank()) {
            views.setViewVisibility(updatedId, View.VISIBLE)
            views.setTextViewText(updatedId, slot.updatedText)
            views.setTextColor(updatedId, palette.textTertiary)
        } else {
            views.setViewVisibility(updatedId, View.GONE)
        }
    }

    private fun buildSlotDisplay(
        context: Context,
        key: String,
        snapshot: ThudoWidgetSnapshot,
        config: ThudoWidgetConfig,
        nowMs: Long,
    ): SlotDisplay {
        val status = snapshot.campusStatus
        return when (key) {
            "campus_card" -> {
                val isLow = status?.isCampusCardLow(config) == true
                val updated = status?.campusCardUpdatedAtMs?.takeIf { it > 0L }?.let {
                    "更新于 ${ThudoWidgetUiHelper.formatRelativePast(it, nowMs)}"
                }
                SlotDisplay(
                    label = context.getString(R.string.widget_campus_card_label),
                    value = ThudoWidgetUiHelper.formatCampusCard(
                        status?.effectiveCampusCardBalance,
                        config.hideSensitiveAmounts,
                    ),
                    updatedText = updated,
                    warningPill = if (isLow) context.getString(R.string.widget_campus_card_low) else null,
                    isWarning = isLow,
                    target = ThudoWidgetUiHelper.TARGET_CAMPUS_CARD,
                )
            }
            "tunet" -> {
                val tunet = snapshot.tunet
                val used = tunet?.usedGb
                val quota = tunet?.freeQuotaGb
                val isOver = used != null && quota != null && quota > 0.0 && used > quota
                val valueStr = if (used != null) String.format(Locale.US, "%.1f GB", used) else "--"
                val sub = tunet?.balanceYuan?.let {
                    "余额 ${ThudoWidgetUiHelper.formatTunetBalance(it, config.hideSensitiveAmounts)}"
                }
                SlotDisplay(
                    label = context.getString(R.string.widget_slot_tunet_label),
                    value = valueStr,
                    updatedText = sub,
                    warningPill = if (isOver) context.getString(R.string.widget_tunet_over_quota) else null,
                    isWarning = isOver,
                    target = ThudoWidgetUiHelper.TARGET_TUNET,
                )
            }
            "laundry" -> {
                val laundry = snapshot.laundry
                val valueStr = if (laundry != null && laundry.totalWashers > 0) {
                    "${laundry.freeWashers}/${laundry.totalWashers} 空闲"
                } else {
                    "--"
                }
                val isFull = laundry != null && laundry.totalWashers > 0 && laundry.freeWashers == 0
                SlotDisplay(
                    label = context.getString(R.string.widget_slot_laundry_label),
                    value = valueStr,
                    updatedText = laundry?.buildingName,
                    warningPill = if (isFull) "暂无空机" else null,
                    isWarning = isFull,
                    target = ThudoWidgetUiHelper.TARGET_LAUNDRY,
                )
            }
            "thos" -> {
                val count = status?.thosPendingCount
                val updated = status?.thosUpdatedAtMs?.takeIf { it > 0L }?.let {
                    "更新于 ${ThudoWidgetUiHelper.formatRelativePast(it, nowMs)}"
                }
                SlotDisplay(
                    label = context.getString(R.string.widget_thos_label),
                    value = if (count != null) "$count 项" else "--",
                    updatedText = updated,
                    warningPill = null,
                    isWarning = false,
                    target = ThudoWidgetUiHelper.TARGET_CAMPUS_STATUS,
                )
            }
            else -> {
                val isLow = status?.isElectricityLow(config) == true
                val updated = status?.electricityUpdatedAtMs?.takeIf { it > 0L }?.let {
                    "更新于 ${ThudoWidgetUiHelper.formatRelativePast(it, nowMs)}"
                }
                SlotDisplay(
                    label = context.getString(R.string.widget_electricity_label),
                    value = ThudoWidgetUiHelper.formatElectricity(
                        status?.effectiveElectricityRemain,
                        config.hideSensitiveAmounts,
                    ),
                    updatedText = updated,
                    warningPill = if (isLow) context.getString(R.string.widget_electricity_low) else null,
                    isWarning = isLow,
                    target = ThudoWidgetUiHelper.TARGET_ELECTRICITY,
                )
            }
        }
    }
}
