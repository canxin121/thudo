package io.github.canxin121.thudo.widget

import android.content.Context
import android.graphics.Bitmap
import android.graphics.Canvas
import android.graphics.Color
import android.graphics.Paint
import android.graphics.PorterDuff
import android.graphics.PorterDuffColorFilter
import android.graphics.RectF
import android.graphics.Typeface
import androidx.annotation.ColorInt
import androidx.annotation.DrawableRes
import androidx.core.content.ContextCompat
import kotlin.math.ceil
import kotlin.math.max
import kotlin.math.min
import kotlin.math.roundToInt

/**
 * High-DPI anti-aliased Canvas -> Bitmap renderers for Android RemoteViews widgets.
 * Gives Android widgets the same visual polish as SwiftUI widgets (180-deg gauges,
 * 360-deg rings, machine dot matrices, tear-off calendar badges, segmented bars,
 * and semantic squircle icon badges) with full dynamic theme & alert coloring.
 */
object ThudoWidgetCanvasRenderer {

    private fun dp(context: Context, value: Float): Float {
        val density = context.resources.displayMetrics.density.coerceIn(1.5f, 3.5f)
        return value * density
    }

    /**
     * Renders either a 180-degree semicircular top-arc gauge (sweepDegrees = 180f)
     * or a 360-degree circular progress ring (sweepDegrees = 360f).
     */
    fun renderArcGaugeBitmap(
        context: Context,
        progress: Float,
        sweepDegrees: Float = 180f,
        widthDp: Float = 96f,
        heightDp: Float = if (sweepDegrees <= 180f) 54f else 96f,
        strokeDp: Float = 8f,
        @ColorInt fillColor: Int,
        @ColorInt trackColor: Int,
    ): Bitmap {
        val w = max(2, dp(context, widthDp).roundToInt())
        val h = max(2, dp(context, heightDp).roundToInt())
        val stroke = dp(context, strokeDp)
        val clamped = progress.coerceIn(0f, 1f)

        val bitmap = Bitmap.createBitmap(w, h, Bitmap.Config.ARGB_8888)
        val canvas = Canvas(bitmap)

        val trackPaint = Paint(Paint.ANTI_ALIAS_FLAG).apply {
            style = Paint.Style.STROKE
            strokeWidth = stroke
            strokeCap = Paint.Cap.ROUND
            color = trackColor
        }
        val fillPaint = Paint(Paint.ANTI_ALIAS_FLAG).apply {
            style = Paint.Style.STROKE
            strokeWidth = stroke
            strokeCap = Paint.Cap.ROUND
            color = fillColor
        }

        val pad = stroke / 2f + dp(context, 1f)
        if (sweepDegrees <= 185f) {
            // 180-deg top semicircle
            val diameter = min(w - pad * 2f, (h - pad * 2f) * 2f).coerceAtLeast(stroke * 2f)
            val left = (w - diameter) / 2f
            val top = pad
            val oval = RectF(left, top, left + diameter, top + diameter)
            canvas.drawArc(oval, 180f, 180f, false, trackPaint)
            if (clamped > 0.005f) {
                canvas.drawArc(oval, 180f, 180f * clamped, false, fillPaint)
            }
        } else {
            // 360-deg full ring starting from 12 o'clock (-90 deg)
            val diameter = (min(w, h) - pad * 2f).coerceAtLeast(stroke * 2f)
            val left = (w - diameter) / 2f
            val top = (h - diameter) / 2f
            val oval = RectF(left, top, left + diameter, top + diameter)
            canvas.drawArc(oval, -90f, 360f, false, trackPaint)
            if (clamped > 0.005f) {
                canvas.drawArc(oval, -90f, 360f * clamped, false, fillPaint)
            }
        }

        return bitmap
    }

    /**
     * Renders a machine status dot matrix (Laundry) or week progress dot grid (TermProgress).
     * When totalCount > capThreshold, collapses cleanly into a 10-slot rounded bar.
     */
    fun renderDotMatrixBitmap(
        context: Context,
        activeCount: Int,
        totalCount: Int,
        @ColorInt activeColor: Int,
        @ColorInt inactiveColor: Int,
        widthDp: Float = 132f,
        heightDp: Float = 22f,
        maxDotsPerRow: Int = 6,
        capThreshold: Int = 12,
    ): Bitmap {
        val w = max(2, dp(context, widthDp).roundToInt())
        val h = max(2, dp(context, heightDp).roundToInt())
        val bitmap = Bitmap.createBitmap(w, h, Bitmap.Config.ARGB_8888)
        val canvas = Canvas(bitmap)

        val safeTotal = max(0, totalCount)
        val safeActive = activeCount.coerceIn(0, safeTotal)
        val activePaint = Paint(Paint.ANTI_ALIAS_FLAG).apply {
            style = Paint.Style.FILL
            color = activeColor
        }
        val inactivePaint = Paint(Paint.ANTI_ALIAS_FLAG).apply {
            style = Paint.Style.FILL
            color = inactiveColor
        }

        if (safeTotal == 0) {
            val barH = dp(context, 5f)
            val top = (h - barH) / 2f
            canvas.drawRoundRect(RectF(0f, top, w.toFloat(), top + barH), barH / 2f, barH / 2f, inactivePaint)
            return bitmap
        }

        if (safeTotal > capThreshold) {
            val slots = 10
            val filled = ((safeActive.toFloat() / safeTotal.toFloat()) * slots).roundToInt().coerceIn(0, slots)
            val gap = dp(context, 3f)
            val slotW = ((w - gap * (slots - 1)) / slots).coerceAtLeast(2f)
            val barH = dp(context, 6f).coerceAtMost(h.toFloat())
            val top = (h - barH) / 2f
            val r = barH / 2f
            for (i in 0 until slots) {
                val left = i * (slotW + gap)
                val paint = if (i < filled) activePaint else inactivePaint
                canvas.drawRoundRect(RectF(left, top, left + slotW, top + barH), r, r, paint)
            }
            return bitmap
        }

        val cols = min(safeTotal, maxDotsPerRow)
        val rows = ceil(safeTotal.toDouble() / cols.toDouble()).toInt().coerceAtLeast(1)
        val gapX = dp(context, 4.5f)
        val gapY = dp(context, 4f)
        val maxDotW = (w - gapX * (cols - 1)) / cols
        val maxDotH = (h - gapY * (rows - 1)) / rows
        val diameter = min(min(maxDotW, maxDotH), dp(context, 8f)).coerceAtLeast(dp(context, 4f))
        val radius = diameter / 2f

        val totalGridH = rows * diameter + (rows - 1) * gapY
        val startY = ((h - totalGridH) / 2f).coerceAtLeast(0f)

        for (idx in 0 until safeTotal) {
            val r = idx / cols
            val c = idx % cols
            val cx = c * (diameter + gapX) + radius
            val cy = startY + r * (diameter + gapY) + radius
            canvas.drawCircle(cx, cy, radius, if (idx < safeActive) activePaint else inactivePaint)
        }

        return bitmap
    }

    /**
     * Renders a crisp 44x48 tear-off calendar badge (colored month header + bold day number).
     */
    fun renderTearOffCalendarBitmap(
        context: Context,
        monthText: String,
        dayText: String,
        @ColorInt headerColor: Int,
        @ColorInt bodyBgColor: Int,
        @ColorInt dayTextColor: Int,
        @ColorInt borderColor: Int,
        widthDp: Float = 44f,
        heightDp: Float = 48f,
    ): Bitmap {
        val w = max(2, dp(context, widthDp).roundToInt())
        val h = max(2, dp(context, heightDp).roundToInt())
        val radius = dp(context, 9f)
        val headerH = dp(context, 16f)

        val bitmap = Bitmap.createBitmap(w, h, Bitmap.Config.ARGB_8888)
        val canvas = Canvas(bitmap)

        // Clip to outer rounded rect
        val outer = RectF(0.5f, 0.5f, w - 0.5f, h - 0.5f)
        val bodyPaint = Paint(Paint.ANTI_ALIAS_FLAG).apply {
            style = Paint.Style.FILL
            color = bodyBgColor
        }
        canvas.drawRoundRect(outer, radius, radius, bodyPaint)

        // Top colored header clipped to top band
        canvas.save()
        canvas.clipRect(0f, 0f, w.toFloat(), headerH)
        val headerPaint = Paint(Paint.ANTI_ALIAS_FLAG).apply {
            style = Paint.Style.FILL
            color = headerColor
        }
        canvas.drawRoundRect(outer, radius, radius, headerPaint)
        canvas.restore()

        // Subtle border
        val strokePaint = Paint(Paint.ANTI_ALIAS_FLAG).apply {
            style = Paint.Style.STROKE
            strokeWidth = dp(context, 1f)
            color = borderColor
        }
        canvas.drawRoundRect(outer, radius, radius, strokePaint)

        // Month text
        val monthPaint = Paint(Paint.ANTI_ALIAS_FLAG).apply {
            color = Color.WHITE
            textSize = dp(context, 9.5f)
            typeface = Typeface.create(Typeface.DEFAULT, Typeface.BOLD)
            textAlign = Paint.Align.CENTER
        }
        val monthFm = monthPaint.fontMetrics
        val monthY = headerH / 2f - (monthFm.ascent + monthFm.descent) / 2f
        canvas.drawText(monthText, w / 2f, monthY, monthPaint)

        // Day number
        val dayPaint = Paint(Paint.ANTI_ALIAS_FLAG).apply {
            color = dayTextColor
            textSize = dp(context, 18.5f)
            typeface = Typeface.create(Typeface.DEFAULT, Typeface.BOLD)
            textAlign = Paint.Align.CENTER
        }
        val dayFm = dayPaint.fontMetrics
        val bodyCenterY = headerH + (h - headerH) / 2f
        val dayY = bodyCenterY - (dayFm.ascent + dayFm.descent) / 2f
        canvas.drawText(dayText, w / 2f, dayY, dayPaint)

        return bitmap
    }

    /**
     * Renders a horizontal segmented proportional bar (LearnUpdates types / Todo urgency).
     */
    fun renderSegmentedBarBitmap(
        context: Context,
        segments: List<Pair<Float, Int>>,
        @ColorInt trackColor: Int,
        widthDp: Float = 240f,
        heightDp: Float = 5f,
    ): Bitmap {
        val w = max(2, dp(context, widthDp).roundToInt())
        val h = max(2, dp(context, heightDp).roundToInt())
        val radius = h / 2f
        val bitmap = Bitmap.createBitmap(w, h, Bitmap.Config.ARGB_8888)
        val canvas = Canvas(bitmap)

        val nonZero = segments.filter { it.first > 0f }
        val total = nonZero.sumOf { it.first.toDouble() }.toFloat()

        if (total <= 0f) {
            val trackPaint = Paint(Paint.ANTI_ALIAS_FLAG).apply {
                style = Paint.Style.FILL
                color = trackColor
            }
            canvas.drawRoundRect(RectF(0f, 0f, w.toFloat(), h.toFloat()), radius, radius, trackPaint)
            return bitmap
        }

        val gap = if (nonZero.size > 1) dp(context, 2.5f) else 0f
        val usableW = (w - gap * (nonZero.size - 1)).coerceAtLeast(1f)
        var cursorX = 0f
        for ((index, pair) in nonZero.withIndex()) {
            val (weight, color) = pair
            val segW = if (index == nonZero.lastIndex) {
                (w - cursorX).coerceAtLeast(dp(context, 4f))
            } else {
                (usableW * (weight / total)).coerceAtLeast(dp(context, 4f))
            }
            val paint = Paint(Paint.ANTI_ALIAS_FLAG).apply {
                style = Paint.Style.FILL
                this.color = color
            }
            canvas.drawRoundRect(
                RectF(cursorX, 0f, min(w.toFloat(), cursorX + segW), h.toFloat()),
                radius,
                radius,
                paint,
            )
            cursorX += segW + gap
        }

        return bitmap
    }

    /**
     * Renders a crisp dynamic-colored linear progress bar (avoids static XML ProgressBar tint bugs).
     */
    fun renderProgressBarBitmap(
        context: Context,
        progress: Float,
        @ColorInt fillColor: Int,
        @ColorInt trackColor: Int,
        widthDp: Float = 220f,
        heightDp: Float = 5f,
    ): Bitmap {
        val w = max(2, dp(context, widthDp).roundToInt())
        val h = max(2, dp(context, heightDp).roundToInt())
        val radius = h / 2f
        val clamped = progress.coerceIn(0f, 1f)

        val bitmap = Bitmap.createBitmap(w, h, Bitmap.Config.ARGB_8888)
        val canvas = Canvas(bitmap)

        val trackPaint = Paint(Paint.ANTI_ALIAS_FLAG).apply {
            style = Paint.Style.FILL
            color = trackColor
        }
        canvas.drawRoundRect(RectF(0f, 0f, w.toFloat(), h.toFloat()), radius, radius, trackPaint)

        if (clamped > 0.005f) {
            val fillPaint = Paint(Paint.ANTI_ALIAS_FLAG).apply {
                style = Paint.Style.FILL
                color = fillColor
            }
            val fillW = max(h.toFloat(), w * clamped)
            canvas.drawRoundRect(RectF(0f, 0f, min(w.toFloat(), fillW), h.toFloat()), radius, radius, fillPaint)
        }

        return bitmap
    }

    /**
     * Renders a semantic-colored squircle icon badge for QuickLaunch tiles.
     */
    fun renderSquircleIconBadgeBitmap(
        context: Context,
        @DrawableRes iconRes: Int,
        @ColorInt iconTint: Int,
        @ColorInt bgTint: Int,
        sizeDp: Float = 36f,
        radiusDp: Float = 11f,
    ): Bitmap {
        val size = max(2, dp(context, sizeDp).roundToInt())
        val radius = dp(context, radiusDp)
        val bitmap = Bitmap.createBitmap(size, size, Bitmap.Config.ARGB_8888)
        val canvas = Canvas(bitmap)

        val bgPaint = Paint(Paint.ANTI_ALIAS_FLAG).apply {
            style = Paint.Style.FILL
            color = bgTint
        }
        canvas.drawRoundRect(RectF(0f, 0f, size.toFloat(), size.toFloat()), radius, radius, bgPaint)

        val drawable = ContextCompat.getDrawable(context, iconRes)?.mutate()
        if (drawable != null) {
            val iconPad = (size * 0.24f).roundToInt()
            drawable.setBounds(iconPad, iconPad, size - iconPad, size - iconPad)
            drawable.colorFilter = PorterDuffColorFilter(iconTint, PorterDuff.Mode.SRC_IN)
            drawable.draw(canvas)
        }

        return bitmap
    }
}
