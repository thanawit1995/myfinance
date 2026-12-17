package com.myfinance.myfinance

import android.appwidget.AppWidgetManager
import android.content.Context
import android.content.SharedPreferences
import android.content.res.Configuration
import android.graphics.Bitmap
import android.graphics.Canvas
import android.graphics.Color
import android.graphics.LinearGradient
import android.graphics.Paint
import android.graphics.Path
import android.graphics.RectF
import android.graphics.Shader
import android.net.Uri
import android.os.Bundle
import android.view.View
import android.widget.RemoteViews
import es.antonborri.home_widget.HomeWidgetLaunchIntent
import es.antonborri.home_widget.HomeWidgetPlugin
import es.antonborri.home_widget.HomeWidgetProvider
import kotlin.math.max
import kotlin.math.roundToInt

class MyFinanceWidget4x1 : HomeWidgetProvider() {
    override fun onUpdate(
        context: Context,
        appWidgetManager: AppWidgetManager,
        appWidgetIds: IntArray,
        widgetData: SharedPreferences
    ) {
        appWidgetIds.forEach { widgetId ->
            val views = OursWidgetRenderer.render(
                context = context,
                appWidgetManager = appWidgetManager,
                widgetId = widgetId,
                widgetData = widgetData,
                size = OursWidgetRenderer.WidgetSize.W4X1
            )
            appWidgetManager.updateAppWidget(widgetId, views)
        }
    }

    override fun onAppWidgetOptionsChanged(
        context: Context,
        appWidgetManager: AppWidgetManager,
        appWidgetId: Int,
        newOptions: Bundle
    ) {
        super.onAppWidgetOptionsChanged(context, appWidgetManager, appWidgetId, newOptions)
        onUpdate(context, appWidgetManager, intArrayOf(appWidgetId), HomeWidgetPlugin.getData(context))
    }
}

class MyFinanceWidget2x2 : HomeWidgetProvider() {
    override fun onUpdate(
        context: Context,
        appWidgetManager: AppWidgetManager,
        appWidgetIds: IntArray,
        widgetData: SharedPreferences
    ) {
        appWidgetIds.forEach { widgetId ->
            val views = OursWidgetRenderer.render(
                context = context,
                appWidgetManager = appWidgetManager,
                widgetId = widgetId,
                widgetData = widgetData,
                size = OursWidgetRenderer.WidgetSize.W2X2
            )
            appWidgetManager.updateAppWidget(widgetId, views)
        }
    }

    override fun onAppWidgetOptionsChanged(
        context: Context,
        appWidgetManager: AppWidgetManager,
        appWidgetId: Int,
        newOptions: Bundle
    ) {
        super.onAppWidgetOptionsChanged(context, appWidgetManager, appWidgetId, newOptions)
        onUpdate(context, appWidgetManager, intArrayOf(appWidgetId), HomeWidgetPlugin.getData(context))
    }
}

class MyFinanceWidget4x2 : HomeWidgetProvider() {
    override fun onUpdate(
        context: Context,
        appWidgetManager: AppWidgetManager,
        appWidgetIds: IntArray,
        widgetData: SharedPreferences
    ) {
        appWidgetIds.forEach { widgetId ->
            val views = OursWidgetRenderer.render(
                context = context,
                appWidgetManager = appWidgetManager,
                widgetId = widgetId,
                widgetData = widgetData,
                size = OursWidgetRenderer.WidgetSize.W4X2
            )
            appWidgetManager.updateAppWidget(widgetId, views)
        }
    }

    override fun onAppWidgetOptionsChanged(
        context: Context,
        appWidgetManager: AppWidgetManager,
        appWidgetId: Int,
        newOptions: Bundle
    ) {
        super.onAppWidgetOptionsChanged(context, appWidgetManager, appWidgetId, newOptions)
        onUpdate(context, appWidgetManager, intArrayOf(appWidgetId), HomeWidgetPlugin.getData(context))
    }
}

private object OursWidgetRenderer {
    enum class WidgetSize(
        val layoutRes: Int,
        val containerId: Int,
        val defaultWidthDp: Int,
        val defaultHeightDp: Int,
        val progressWidthDp: Int,
        val progressHeightDp: Int
    ) {
        W4X1(R.layout.widget_4x1, R.id.widget_4x1_container, 340, 72, 180, 6),
        W2X2(R.layout.widget_2x2, R.id.widget_2x2_container, 170, 172, 146, 7),
        W4X2(R.layout.widget_4x2, R.id.widget_4x2_container, 340, 172, 310, 8)
    }

    private data class Palette(
        val gradColors: IntArray,
        val solidColor: Int,
        val borderColor: Int,
        val textPrimary: Int,
        val textSecondary: Int,
        val subtleBg: Int,
        val dividerColor: Int,
        val trackBg: Int,
        val accent: Int,
        val todayText: Int,
        val statusColor: Int,
        val statusBg: Int,
        val progressStart: Int,
        val progressEnd: Int,
        val radiusDp: Float,
        val useCustomBackground: Boolean
    )

    fun render(
        context: Context,
        appWidgetManager: AppWidgetManager,
        widgetId: Int,
        widgetData: SharedPreferences,
        size: WidgetSize
    ): RemoteViews {
        val isThai = widgetData.getString("language", "th") != "en"
        val themeStyle = widgetData.getString("theme_style", "vault") ?: "vault"
        val themeMode = widgetData.getString("theme_mode", "system") ?: "system"
        val storedIsDark = widgetData.getBoolean("is_dark", false)
        val systemIsDark = (context.resources.configuration.uiMode and Configuration.UI_MODE_NIGHT_MASK) ==
            Configuration.UI_MODE_NIGHT_YES
        val isDark = if (themeMode == "system") systemIsDark else storedIsDark

        val isLumi = themeStyle == "lumi"
        val isProj = widgetData.getBoolean("is_special_project", false)
        val health = widgetData.getString("health_state", "normal") ?: "normal"

        val bgMode = widgetData.getString("bg_mode", "theme") ?: "theme"
        val customHex = widgetData.getString("custom_color_hex", "#FFEBF3") ?: "#FFEBF3"
        val opacity = widgetData.getInt("opacity", 100).coerceIn(0, 100)
        val textTone = widgetData.getString("text_tone", "auto") ?: "auto"

        val palette = resolvePalette(
            isLumi = isLumi,
            isDark = isDark,
            isProj = isProj,
            health = health,
            bgMode = bgMode,
            customHex = customHex,
            opacity = opacity,
            textTone = textTone
        )

        val density = context.resources.displayMetrics.density.coerceAtLeast(1f)
        val bgScale = density.coerceAtMost(1.25f)
        val barScale = density.coerceAtMost(1.5f)
        val options = appWidgetManager.getAppWidgetOptions(widgetId)
        val minW = options.getInt(AppWidgetManager.OPTION_APPWIDGET_MIN_WIDTH, 0)
        val minH = options.getInt(AppWidgetManager.OPTION_APPWIDGET_MIN_HEIGHT, 0)
        val widthDp = if (minW > 40) minW else size.defaultWidthDp
        val heightDp = if (minH > 30) minH else size.defaultHeightDp

        val bgBitmap = createCardBackgroundBitmap(
            widthPx = (widthDp * bgScale).roundToInt().coerceIn(120, 480),
            heightPx = (heightDp * bgScale).roundToInt().coerceIn(60, 320),
            radiusPx = palette.radiusDp * bgScale,
            strokePx = max(1f, 1f * bgScale),
            palette = palette,
            opacity = opacity
        )

        val percent = widgetData.getInt("progress_percent", 0).coerceIn(0, 100)
        val progressBitmap = createProgressBitmap(
            widthPx = (size.progressWidthDp * barScale).roundToInt().coerceIn(120, 520),
            heightPx = (size.progressHeightDp * barScale).roundToInt().coerceIn(8, 24),
            percent = percent,
            trackColor = palette.trackBg,
            startColor = palette.progressStart,
            endColor = palette.progressEnd
        )

        val headerBadgeText = widgetData.getString(
            "header_badge_text",
            if (isThai) "งบเดือนนี้" else "Monthly Budget"
        ) ?: ""
        val compactMonthText = widgetData.getString(
            "compact_month_text",
            if (isThai) "เดือนนี้" else "Month"
        ) ?: ""
        val statusPillText = widgetData.getString(
            "status_pill_text",
            if (isThai) "เหลือ 100%" else "100% left"
        ) ?: ""
        val todayLabel = widgetData.getString(
            "today_label",
            if (isThai) "วันนี้ใช้ไป" else "Spent today"
        ) ?: ""
        val todayAmountText = widgetData.getString("today_amount_text", "฿0") ?: "฿0"
        val spentBudgetLabel = widgetData.getString(
            "spent_budget_label",
            if (isThai) "ใช้ไป / งบประมาณ" else "Spent / Budget"
        ) ?: ""
        val spentBudgetText = widgetData.getString("spent_budget_text", "฿0 / ฿0") ?: "฿0 / ฿0"
        val remainingSubtleText = widgetData.getString(
            "remaining_subtle_text",
            if (isThai) "คงเหลือ ฿0" else "Left ฿0"
        ) ?: ""

        val views = RemoteViews(context.packageName, size.layoutRes)
        views.setImageViewBitmap(R.id.widget_bg_image, bgBitmap)
        views.setImageViewBitmap(R.id.budget_progress_image, progressBitmap)

        views.setTextViewText(R.id.today_label, todayLabel)
        views.setTextColor(R.id.today_label, palette.todayText)
        views.setTextViewText(R.id.today_amount, todayAmountText)
        views.setTextColor(R.id.today_amount, palette.todayText)

        views.setTextViewText(R.id.spent_budget_text, spentBudgetText)
        views.setTextColor(R.id.spent_budget_text, palette.textPrimary)
        views.setTextViewText(R.id.percent_text, "$percent%")
        views.setTextColor(R.id.percent_text, palette.textSecondary)
        views.setTextViewText(R.id.remaining_subtle_text, remainingSubtleText)
        views.setTextColor(R.id.remaining_subtle_text, palette.textSecondary)

        when (size) {
            WidgetSize.W4X1 -> {
                val barColor = if (health == "normal") palette.accent else palette.statusColor
                tintImageView(views, R.id.w4x1_accent_bar, barColor)
                tintImageView(views, R.id.divider_vertical, palette.dividerColor)
            }
            WidgetSize.W2X2 -> {
                tintImageView(views, R.id.header_badge_bg, palette.subtleBg)
                views.setTextViewText(R.id.compact_month_text, compactMonthText)
                views.setTextColor(
                    R.id.compact_month_text,
                    if (isProj) palette.textPrimary else palette.accent
                )
                views.setTextViewText(
                    R.id.spent_budget_label,
                    if (isThai) "ใช้ไป / งบ" else "Spent / Budget"
                )
                views.setTextColor(R.id.spent_budget_label, palette.textSecondary)
            }
            WidgetSize.W4X2 -> {
                tintImageView(views, R.id.header_badge_bg, palette.subtleBg)
                views.setTextViewText(R.id.header_badge_text, headerBadgeText)
                views.setTextColor(
                    R.id.header_badge_text,
                    if (isProj) palette.textPrimary else palette.accent
                )

                tintImageView(views, R.id.status_pill_bg, palette.statusBg)
                views.setTextViewText(R.id.status_pill_text, statusPillText)
                views.setTextColor(R.id.status_pill_text, palette.statusColor)

                tintImageView(views, R.id.divider_vertical, palette.dividerColor)
                tintImageView(views, R.id.divider_horizontal, palette.dividerColor)

                views.setTextViewText(R.id.spent_budget_label, spentBudgetLabel)
                views.setTextColor(R.id.spent_budget_label, palette.textSecondary)

                val recentTitle = widgetData.getString(
                    "recent_title",
                    if (isThai) "รายการล่าสุด" else "Recent"
                ) ?: ""
                val rec1Title = widgetData.getString("recent1_title", "") ?: ""
                val rec1Amount = widgetData.getString("recent1_amount", "") ?: ""
                val rec2Title = widgetData.getString("recent2_title", "") ?: ""
                val rec2Amount = widgetData.getString("recent2_amount", "") ?: ""

                views.setTextViewText(R.id.recent_title, recentTitle)
                views.setTextColor(R.id.recent_title, palette.textSecondary)

                views.setTextViewText(
                    R.id.recent1_title,
                    rec1Title.ifEmpty { if (isThai) "ยังไม่มีรายการ" else "No items yet" }
                )
                views.setTextColor(R.id.recent1_title, palette.textPrimary)
                views.setTextViewText(R.id.recent1_amount, rec1Amount.ifEmpty { "—" })
                views.setTextColor(R.id.recent1_amount, palette.textPrimary)

                if (rec2Title.isEmpty()) {
                    views.setViewVisibility(R.id.recent_row_2, View.GONE)
                } else {
                    views.setViewVisibility(R.id.recent_row_2, View.VISIBLE)
                    views.setTextViewText(R.id.recent2_title, rec2Title)
                    views.setTextColor(R.id.recent2_title, palette.textPrimary)
                    views.setTextViewText(R.id.recent2_amount, rec2Amount)
                    views.setTextColor(R.id.recent2_amount, palette.textPrimary)
                }
            }
        }

        // 1-Tap anywhere on widget launches QuickAddScreen via Deep Link
        val pendingIntent = HomeWidgetLaunchIntent.getActivity(
            context,
            MainActivity::class.java,
            Uri.parse("ours://widget/quick-add")
        )
        views.setOnClickPendingIntent(size.containerId, pendingIntent)

        return views
    }

    private fun tintImageView(views: RemoteViews, viewId: Int, argb: Int) {
        val alpha = Color.alpha(argb)
        val opaqueRgb = argb or 0xFF000000.toInt()
        views.setInt(viewId, "setColorFilter", opaqueRgb)
        views.setInt(viewId, "setImageAlpha", alpha)
    }

    private fun parseHexColor(hex: String, fallback: Int): Int {
        return try {
            Color.parseColor(if (hex.startsWith("#")) hex else "#$hex")
        } catch (_: Exception) {
            fallback
        }
    }

    private fun isDarkColor(color: Int): Boolean {
        val r = Color.red(color)
        val g = Color.green(color)
        val b = Color.blue(color)
        return (0.299 * r + 0.587 * g + 0.114 * b) < 140.0
    }

    private fun resolvePalette(
        isLumi: Boolean,
        isDark: Boolean,
        isProj: Boolean,
        health: String,
        bgMode: String,
        customHex: String,
        opacity: Int,
        textTone: String
    ): Palette {
        val customColor = parseHexColor(customHex, 0xFFFFEBF3.toInt())
        val useCustomStyle = bgMode != "theme" || opacity < 100 || textTone != "auto"

        val useLightText = when (textTone) {
            "light" -> true
            "dark" -> false
            else -> when {
                opacity < 45 -> isDark
                bgMode == "custom" -> isDarkColor(customColor)
                else -> isDark
            }
        }

        val accent = when {
            isProj -> if (isDark) 0xFF7DD3FC.toInt() else 0xFF0284C7.toInt()
            isLumi -> if (isDark) 0xFFFF75A9.toInt() else 0xFFFF4B8E.toInt()
            else -> if (isDark) 0xFFD4A459.toInt() else 0xFFA9782E.toInt()
        }

        var textPrimary: Int
        var textSecondary: Int
        var subtleBg: Int
        var dividerColor: Int
        var trackBg: Int
        var todayText: Int

        if (useCustomStyle) {
            if (useLightText) {
                textPrimary = Color.WHITE
                textSecondary = Color.argb(210, 255, 255, 255)
                subtleBg = Color.argb(if (opacity == 0) 44 else 36, 255, 255, 255)
                dividerColor = Color.argb(62, 255, 255, 255)
                trackBg = Color.argb(56, 255, 255, 255)
                todayText = when {
                    isProj -> 0xFFBAE6FD.toInt()
                    isLumi -> 0xFFFFA8C8.toInt()
                    else -> 0xFFF6D08A.toInt()
                }
            } else {
                textPrimary = 0xFF181816.toInt()
                textSecondary = 0xFF4A4640.toInt()
                subtleBg = if (opacity == 0) {
                    Color.argb(135, 255, 255, 255)
                } else {
                    Color.argb(18, 24, 24, 22)
                }
                dividerColor = Color.argb(38, 24, 24, 22)
                trackBg = Color.argb(38, 24, 24, 22)
                todayText = when {
                    isProj -> 0xFF0369A1.toInt()
                    isLumi -> 0xFFBE185D.toInt()
                    else -> 0xFF8A5A12.toInt()
                }
            }
        } else if (isProj) {
            textPrimary = if (isDark) Color.WHITE else 0xFF0C3559.toInt()
            textSecondary = if (isDark) 0xFFC3DDF5.toInt() else 0xFF2E5B80.toInt()
            subtleBg = if (isDark) 0x297DD3FC else 0xDCFFFFFF.toInt()
            dividerColor = if (isDark) 0x4D7DD3FC else 0xFFBAE6FD.toInt()
            trackBg = if (isDark) 0x38BBD7F0 else 0xFFCBE7FA.toInt()
            todayText = if (isDark) 0xFFBAE6FD.toInt() else 0xFF0369A1.toInt()
        } else if (isLumi) {
            textPrimary = if (isDark) 0xFFFFF5F8.toInt() else 0xFF332B32.toInt()
            textSecondary = if (isDark) 0xFFDECFE8.toInt() else 0xFF66575E.toInt()
            subtleBg = if (isDark) 0x1AFFFFFF else 0xDCFFFFFF.toInt()
            dividerColor = if (isDark) 0xFF573B70.toInt() else 0xFFF5C4D8.toInt()
            trackBg = if (isDark) 0xFF3D2A4E.toInt() else 0xFFF9D5E5.toInt()
            todayText = if (isDark) 0xFFFFA8C8.toInt() else 0xFF9D174D.toInt()
        } else {
            textPrimary = if (isDark) 0xFFF5F0E6.toInt() else 0xFF181816.toInt()
            textSecondary = if (isDark) 0xFFD5D2C8.toInt() else 0xFF554F44.toInt()
            subtleBg = if (isDark) 0xFF272D34.toInt() else 0xFFEFE5D4.toInt()
            dividerColor = if (isDark) 0xFF3E4650.toInt() else 0xFFDECBB0.toInt()
            trackBg = if (isDark) 0xFF2E343C.toInt() else 0xFFE5DAC7.toInt()
            todayText = if (isDark) 0xFFEAC381.toInt() else 0xFF7C5418.toInt()
        }

        val statusColor: Int
        val statusBg: Int
        val progressStart: Int
        val progressEnd: Int

        when (health) {
            "warning" -> {
                statusColor = if (useLightText) 0xFFFBBF24.toInt() else 0xFFB45309.toInt()
                statusBg = if (useLightText) 0xFF3B2814.toInt() else 0xFFFEF3C7.toInt()
                progressStart = 0xFFF59E0B.toInt()
                progressEnd = 0xFFFB923C.toInt()
                todayText = statusColor
            }
            "over" -> {
                statusColor = if (useLightText) 0xFFFF6E82.toInt() else 0xFFE11D48.toInt()
                statusBg = if (useLightText) 0xFF451A28.toInt() else 0xFFFFE4E9.toInt()
                progressStart = 0xFFE64A63.toInt()
                progressEnd = 0xFFFF6B81.toInt()
                todayText = statusColor
            }
            else -> {
                statusColor = if (useLightText) 0xFF6EE7B7.toInt() else 0xFF157A49.toInt()
                statusBg = if (useLightText) 0xFF16352B.toInt() else 0xFFE6FAEE.toInt()
                if (isProj) {
                    progressStart = if (isDark) 0xFF38BDF8.toInt() else 0xFF0284C7.toInt()
                    progressEnd = if (isDark) 0xFF7DD3FC.toInt() else 0xFF38BDF8.toInt()
                } else if (isLumi) {
                    progressStart = if (isDark) 0xFFFF6BA3.toInt() else 0xFFFF5B9A.toInt()
                    progressEnd = if (isDark) 0xFFFFA3C6.toInt() else 0xFFFF8AB8.toInt()
                } else {
                    progressStart = if (isDark) 0xFFC99A52.toInt() else 0xFFA9782E.toInt()
                    progressEnd = if (isDark) 0xFFEAC381.toInt() else 0xFFD4A153.toInt()
                }
            }
        }

        val gradColors: IntArray
        val solidBase: Int
        var borderColor: Int
        val useCustomBackground = bgMode != "theme" || opacity < 100

        if (isProj) {
            gradColors = if (isDark) {
                intArrayOf(0xFF0D2E52.toInt(), 0xFF164475.toInt())
            } else {
                intArrayOf(0xFFCBEBFF.toInt(), 0xFFEFF9FF.toInt(), 0xFFFFF9E8.toInt())
            }
            solidBase = if (isDark) 0xFF113862.toInt() else 0xFFDCF1FF.toInt()
            borderColor = if (isDark) 0x7338BDF8 else 0xFF7DD3FC.toInt()
        } else if (isLumi) {
            gradColors = if (isDark) {
                intArrayOf(0xFF2A1B36.toInt(), 0xFF20152D.toInt(), 0xFF2E1A30.toInt())
            } else {
                intArrayOf(0xFFFFFDF8.toInt(), 0xFFFFEBF3.toInt(), 0xFFFFF4D6.toInt())
            }
            solidBase = if (isDark) 0xFF251830.toInt() else 0xFFFFEBF3.toInt()
            borderColor = if (isDark) 0xFF4A335E.toInt() else 0xFFF8C6DC.toInt()
        } else {
            gradColors = if (isDark) {
                intArrayOf(0xFF1E2328.toInt(), 0xFF171B1F.toInt())
            } else {
                intArrayOf(0xFFFFFDF9.toInt(), 0xFFF7EFE1.toInt())
            }
            solidBase = if (isDark) 0xFF1B2025.toInt() else 0xFFF9F3E8.toInt()
            borderColor = if (isDark) 0xFF343B43.toInt() else 0xFFE4D5BC.toInt()
        }

        val effectiveSolid = if (bgMode == "custom") customColor else solidBase
        if (opacity == 0) {
            borderColor = Color.TRANSPARENT
        } else if (useCustomBackground) {
            val alphaNorm = opacity / 100f
            borderColor = if (useLightText) {
                val bAlpha = ((alphaNorm * 0.45f + 0.08f).coerceIn(0f, 0.30f) * 255).roundToInt()
                Color.argb(bAlpha, 255, 255, 255)
            } else {
                val bAlpha = ((alphaNorm * 0.25f + 0.05f).coerceIn(0f, 0.18f) * 255).roundToInt()
                Color.argb(bAlpha, 24, 24, 22)
            }
        }

        return Palette(
            gradColors = gradColors,
            solidColor = effectiveSolid,
            borderColor = borderColor,
            textPrimary = textPrimary,
            textSecondary = textSecondary,
            subtleBg = subtleBg,
            dividerColor = dividerColor,
            trackBg = trackBg,
            accent = accent,
            todayText = todayText,
            statusColor = statusColor,
            statusBg = statusBg,
            progressStart = progressStart,
            progressEnd = progressEnd,
            radiusDp = if (isLumi) 24f else 20f,
            useCustomBackground = useCustomBackground
        )
    }

    private fun createCardBackgroundBitmap(
        widthPx: Int,
        heightPx: Int,
        radiusPx: Float,
        strokePx: Float,
        palette: Palette,
        opacity: Int
    ): Bitmap {
        if (opacity <= 0) {
            return Bitmap.createBitmap(1, 1, Bitmap.Config.ARGB_8888)
        }

        val bitmap = Bitmap.createBitmap(widthPx, heightPx, Bitmap.Config.ARGB_8888)
        val canvas = Canvas(bitmap)
        val inset = strokePx / 2f
        val rect = RectF(inset, inset, widthPx - inset, heightPx - inset)

        val fillPaint = Paint(Paint.ANTI_ALIAS_FLAG).apply {
            style = Paint.Style.FILL
            if (!palette.useCustomBackground && opacity >= 100) {
                shader = LinearGradient(
                    0f,
                    0f,
                    widthPx.toFloat(),
                    heightPx.toFloat(),
                    palette.gradColors,
                    null,
                    Shader.TileMode.CLAMP
                )
            } else {
                val alpha255 = ((opacity / 100f) * 255f).roundToInt().coerceIn(0, 255)
                color = Color.argb(
                    alpha255,
                    Color.red(palette.solidColor),
                    Color.green(palette.solidColor),
                    Color.blue(palette.solidColor)
                )
            }
        }
        canvas.drawRoundRect(rect, radiusPx, radiusPx, fillPaint)

        if (Color.alpha(palette.borderColor) > 0) {
            val strokePaint = Paint(Paint.ANTI_ALIAS_FLAG).apply {
                style = Paint.Style.STROKE
                strokeWidth = strokePx
                color = palette.borderColor
            }
            canvas.drawRoundRect(rect, radiusPx, radiusPx, strokePaint)
        }

        return bitmap
    }

    private fun createProgressBitmap(
        widthPx: Int,
        heightPx: Int,
        percent: Int,
        trackColor: Int,
        startColor: Int,
        endColor: Int
    ): Bitmap {
        val bitmap = Bitmap.createBitmap(widthPx, heightPx, Bitmap.Config.ARGB_8888)
        val canvas = Canvas(bitmap)
        val radius = heightPx / 2f
        val trackRect = RectF(0f, 0f, widthPx.toFloat(), heightPx.toFloat())

        val clipPath = Path().apply {
            addRoundRect(trackRect, radius, radius, Path.Direction.CW)
        }
        canvas.clipPath(clipPath)

        val trackPaint = Paint(Paint.ANTI_ALIAS_FLAG).apply {
            style = Paint.Style.FILL
            color = trackColor
        }
        canvas.drawRoundRect(trackRect, radius, radius, trackPaint)

        if (percent > 0) {
            val fillWidth = max(heightPx.toFloat(), widthPx * (percent / 100f))
                .coerceAtMost(widthPx.toFloat())
            val fillRect = RectF(0f, 0f, fillWidth, heightPx.toFloat())
            val fillPaint = Paint(Paint.ANTI_ALIAS_FLAG).apply {
                style = Paint.Style.FILL
                shader = LinearGradient(
                    0f,
                    0f,
                    fillWidth,
                    0f,
                    startColor,
                    endColor,
                    Shader.TileMode.CLAMP
                )
            }
            canvas.drawRoundRect(fillRect, radius, radius, fillPaint)
        }

        return bitmap
    }
}
