package io.github.canxin121.thudo.widget

import android.appwidget.AppWidgetManager
import android.content.Context
import android.content.SharedPreferences
import android.os.Bundle
import android.widget.RemoteViews
import com.widgetskit.widgets_kit.WidgetsKitProvider

abstract class ThudoBaseWidgetProvider : WidgetsKitProvider() {

    override fun onUpdate(
        context: Context,
        appWidgetManager: AppWidgetManager,
        appWidgetIds: IntArray,
        widgetData: SharedPreferences,
    ) {
        val snapshot = ThudoWidgetSnapshot.fromPreferences(widgetData)
        val nowMs = System.currentTimeMillis()
        for (widgetId in appWidgetIds) {
            val options = appWidgetManager.getAppWidgetOptions(widgetId)
            val minWidthDp = options.getInt(AppWidgetManager.OPTION_APPWIDGET_MIN_WIDTH, 250)
            val minHeightDp = options.getInt(AppWidgetManager.OPTION_APPWIDGET_MIN_HEIGHT, 110)
            val isCompact = minWidthDp in 1 until ThudoWidgetUiHelper.COMPACT_WIDTH_THRESHOLD_DP
            val views = buildViews(context, snapshot, nowMs, isCompact, minWidthDp, minHeightDp)
            appWidgetManager.updateAppWidget(widgetId, views)
        }
    }

    override fun onAppWidgetOptionsChanged(
        context: Context,
        appWidgetManager: AppWidgetManager,
        appWidgetId: Int,
        newOptions: Bundle,
    ) {
        super.onAppWidgetOptionsChanged(context, appWidgetManager, appWidgetId, newOptions)
        val prefs = context.getSharedPreferences(
            ThudoWidgetSnapshot.WIDGETS_KIT_PREFS,
            Context.MODE_PRIVATE,
        )
        val snapshot = ThudoWidgetSnapshot.fromPreferences(prefs)
        val nowMs = System.currentTimeMillis()
        val minWidthDp = newOptions.getInt(AppWidgetManager.OPTION_APPWIDGET_MIN_WIDTH, 250)
        val minHeightDp = newOptions.getInt(AppWidgetManager.OPTION_APPWIDGET_MIN_HEIGHT, 110)
        val isCompact = minWidthDp in 1 until ThudoWidgetUiHelper.COMPACT_WIDTH_THRESHOLD_DP
        val views = buildViews(context, snapshot, nowMs, isCompact, minWidthDp, minHeightDp)
        appWidgetManager.updateAppWidget(appWidgetId, views)
    }

    protected abstract fun buildViews(
        context: Context,
        snapshot: ThudoWidgetSnapshot?,
        nowMs: Long,
        isCompact: Boolean,
        minWidthDp: Int,
        minHeightDp: Int,
    ): RemoteViews
}
