package io.github.canxin121.thudo.widget

import android.content.Context
import android.view.View
import android.widget.RemoteViews
import io.github.canxin121.thudo.R

class ThudoQuickLaunchWidgetProvider : ThudoBaseWidgetProvider() {

    private data class QuickTargetSpec(
        val target: String,
        val labelRes: Int,
        val iconRes: Int,
    )

    override fun buildViews(
        context: Context,
        snapshot: ThudoWidgetSnapshot?,
        nowMs: Long,
        isCompact: Boolean,
        minWidthDp: Int,
        minHeightDp: Int,
    ): RemoteViews {
        val views = RemoteViews(context.packageName, R.layout.widget_thudo_quick_launch)
        val config = snapshot?.config ?: ThudoWidgetConfig()
        val palette = ThudoWidgetUiHelper.applyRootTheme(
            views = views,
            context = context,
            config = config,
            isCompact = isCompact,
            hasHeader = false,
        )

        val resolvedTargets = resolveTargets(config.quickLaunchTargets)

        if (isCompact) {
            views.setViewVisibility(R.id.quick_launch_row_4x1, View.GONE)
            views.setViewVisibility(R.id.quick_launch_grid_2x2, View.VISIBLE)
            bindButton(views, context, resolvedTargets[0], palette, R.id.ql_grid_btn_1, R.id.ql_grid_icon_1, R.id.ql_grid_label_1)
            bindButton(views, context, resolvedTargets[1], palette, R.id.ql_grid_btn_2, R.id.ql_grid_icon_2, R.id.ql_grid_label_2)
            bindButton(views, context, resolvedTargets[2], palette, R.id.ql_grid_btn_3, R.id.ql_grid_icon_3, R.id.ql_grid_label_3)
            bindButton(views, context, resolvedTargets[3], palette, R.id.ql_grid_btn_4, R.id.ql_grid_icon_4, R.id.ql_grid_label_4)
        } else {
            views.setViewVisibility(R.id.quick_launch_row_4x1, View.VISIBLE)
            views.setViewVisibility(R.id.quick_launch_grid_2x2, View.GONE)
            bindButton(views, context, resolvedTargets[0], palette, R.id.ql_btn_1, R.id.ql_icon_1, R.id.ql_label_1)
            bindButton(views, context, resolvedTargets[1], palette, R.id.ql_btn_2, R.id.ql_icon_2, R.id.ql_label_2)
            bindButton(views, context, resolvedTargets[2], palette, R.id.ql_btn_3, R.id.ql_icon_3, R.id.ql_label_3)
            bindButton(views, context, resolvedTargets[3], palette, R.id.ql_btn_4, R.id.ql_icon_4, R.id.ql_label_4)
        }

        return views
    }

    private fun semanticTint(
        target: String,
        palette: ThudoWidgetUiHelper.ResolvedPalette,
    ): Pair<Int, Int> {
        return when (target) {
            ThudoWidgetUiHelper.TARGET_TODOS -> palette.dangerColor to palette.pillDangerBg
            ThudoWidgetUiHelper.TARGET_LIBRARY,
            ThudoWidgetUiHelper.TARGET_TUNET,
            -> palette.successColor to palette.pillSuccessBg
            ThudoWidgetUiHelper.TARGET_ELECTRICITY,
            ThudoWidgetUiHelper.TARGET_CAMPUS_CARD,
            -> palette.warningColor to palette.pillWarningBg
            ThudoWidgetUiHelper.TARGET_CLASSROOMS,
            ThudoWidgetUiHelper.TARGET_LAUNDRY,
            -> 0xFF0EA5E9.toInt() to 0x260EA5E9
            else -> palette.accentColor to palette.pillAccentBg
        }
    }

    private fun bindButton(
        views: RemoteViews,
        context: Context,
        spec: QuickTargetSpec,
        palette: ThudoWidgetUiHelper.ResolvedPalette,
        containerId: Int,
        iconId: Int,
        labelId: Int,
    ) {
        views.setInt(containerId, "setBackgroundResource", palette.innerCardBgRes)
        val (iconTint, bgTint) = semanticTint(spec.target, palette)
        val badgeBitmap = ThudoWidgetCanvasRenderer.renderSquircleIconBadgeBitmap(
            context = context,
            iconRes = spec.iconRes,
            iconTint = iconTint,
            bgTint = bgTint,
            sizeDp = 34f,
            radiusDp = 10f,
        )
        views.setImageViewBitmap(iconId, badgeBitmap)
        views.setTextViewText(labelId, context.getString(spec.labelRes))
        views.setTextColor(labelId, palette.textPrimary)
        views.setOnClickPendingIntent(
            containerId,
            ThudoWidgetUiHelper.openAppPendingIntent(context, spec.target),
        )
    }

    private fun resolveTargets(configured: List<String>): List<QuickTargetSpec> {
        val result = ArrayList<QuickTargetSpec>(4)
        for (key in configured) {
            val spec = specFor(key) ?: continue
            if (result.none { it.target == spec.target }) {
                result.add(spec)
            }
            if (result.size == 4) break
        }
        for (fallback in ThudoWidgetConfig.DEFAULT_QUICK_LAUNCH_TARGETS) {
            if (result.size >= 4) break
            val spec = specFor(fallback) ?: continue
            if (result.none { it.target == spec.target }) {
                result.add(spec)
            }
        }
        return result
    }

    private fun specFor(key: String): QuickTargetSpec? {
        return when (key) {
            ThudoWidgetUiHelper.TARGET_SCHEDULE ->
                QuickTargetSpec(ThudoWidgetUiHelper.TARGET_SCHEDULE, R.string.widget_ql_schedule, R.drawable.widget_thudo_ic_schedule)
            ThudoWidgetUiHelper.TARGET_TODOS ->
                QuickTargetSpec(ThudoWidgetUiHelper.TARGET_TODOS, R.string.widget_ql_todos, R.drawable.widget_thudo_ic_todos)
            ThudoWidgetUiHelper.TARGET_LIBRARY ->
                QuickTargetSpec(ThudoWidgetUiHelper.TARGET_LIBRARY, R.string.widget_ql_library, R.drawable.widget_thudo_ic_library)
            ThudoWidgetUiHelper.TARGET_CLASSROOMS ->
                QuickTargetSpec(ThudoWidgetUiHelper.TARGET_CLASSROOMS, R.string.widget_ql_classrooms, R.drawable.widget_thudo_ic_classrooms)
            ThudoWidgetUiHelper.TARGET_LAUNDRY ->
                QuickTargetSpec(ThudoWidgetUiHelper.TARGET_LAUNDRY, R.string.widget_ql_laundry, R.drawable.widget_thudo_ic_laundry)
            ThudoWidgetUiHelper.TARGET_ELECTRICITY ->
                QuickTargetSpec(ThudoWidgetUiHelper.TARGET_ELECTRICITY, R.string.widget_ql_electricity, R.drawable.widget_thudo_ic_electricity)
            ThudoWidgetUiHelper.TARGET_LEARN ->
                QuickTargetSpec(ThudoWidgetUiHelper.TARGET_LEARN, R.string.widget_ql_learn, R.drawable.widget_thudo_ic_learn)
            ThudoWidgetUiHelper.TARGET_TUNET ->
                QuickTargetSpec(ThudoWidgetUiHelper.TARGET_TUNET, R.string.widget_ql_tunet, R.drawable.widget_thudo_ic_tunet)
            ThudoWidgetUiHelper.TARGET_CAMPUS_CARD ->
                QuickTargetSpec(ThudoWidgetUiHelper.TARGET_CAMPUS_CARD, R.string.widget_ql_campus_card, R.drawable.widget_thudo_ic_campus_card)
            else -> null
        }
    }
}
