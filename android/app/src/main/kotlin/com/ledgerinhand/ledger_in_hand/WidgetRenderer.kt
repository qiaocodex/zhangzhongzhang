package com.ledgerinhand.ledger_in_hand

import android.app.PendingIntent
import android.content.Context
import android.content.Intent
import android.view.View
import android.widget.RemoteViews

/** 把快照内容渲染为 RemoteViews：同一布局通过显隐适配 14 种规格与 8 类内容。 */
object WidgetRenderer {
    private const val DEFAULT_ACCENT = 0xFF0E9F87.toInt()

    private val rowIds = intArrayOf(
        R.id.widget_row_1, R.id.widget_row_2, R.id.widget_row_3, R.id.widget_row_4,
    )
    private val rowLabelIds = intArrayOf(
        R.id.widget_row_label_1, R.id.widget_row_label_2,
        R.id.widget_row_label_3, R.id.widget_row_label_4,
    )
    private val rowValueIds = intArrayOf(
        R.id.widget_row_value_1, R.id.widget_row_value_2,
        R.id.widget_row_value_3, R.id.widget_row_value_4,
    )

    fun build(context: Context, kind: String, spec: WidgetSpec): RemoteViews {
        val views = RemoteViews(context.packageName, R.layout.widget_view)
        val snapshot = WidgetDataStore.read(context)
        val content = WidgetDataStore.content(snapshot, kind)
        val accent = snapshot?.optLong("themeColor")?.toInt() ?: DEFAULT_ACCENT

        // 主题色：顶部装饰条 + 主数值；深浅色文字跟随系统夜间模式。
        views.setInt(R.id.widget_accent, "setBackgroundColor", accent)
        views.setTextColor(R.id.widget_value, accent)

        views.setTextViewText(
            R.id.widget_title,
            content?.optString("title").orEmpty().ifEmpty {
                context.getString(R.string.widget_fallback_title)
            },
        )

        val value = content?.optString("value").orEmpty()
        views.setTextViewText(R.id.widget_value, value)
        views.setViewVisibility(
            R.id.widget_value,
            if (value.isEmpty()) View.GONE else View.VISIBLE,
        )

        val caption = content?.optString("caption").orEmpty()
        views.setTextViewText(R.id.widget_caption, caption)
        views.setViewVisibility(
            R.id.widget_caption,
            if (caption.isEmpty()) View.GONE else View.VISIBLE,
        )

        // 预算 / 月进度：小规格隐藏进度条。
        val progress = content?.optDouble("progress", -1.0) ?: -1.0
        if (progress >= 0 && spec.showProgress) {
            views.setViewVisibility(R.id.widget_progress, View.VISIBLE)
            views.setInt(
                R.id.widget_progress,
                "setProgress",
                (progress * 100).toInt().coerceIn(0, 100),
            )
            val progressText = content?.optString("progressText").orEmpty()
            views.setTextViewText(R.id.widget_progress_text, progressText)
            views.setViewVisibility(
                R.id.widget_progress_text,
                if (progressText.isEmpty()) View.GONE else View.VISIBLE,
            )
        } else {
            views.setViewVisibility(R.id.widget_progress, View.GONE)
            views.setViewVisibility(R.id.widget_progress_text, View.GONE)
        }

        // 列表行：按规格容量裁剪，多余行隐藏。
        val lines = content?.optJSONArray("lines")
        val capacity = if (content?.optBoolean("quickAdd") == true) 0 else spec.rowCapacity
        for (i in rowIds.indices) {
            val line = if (i < capacity) lines?.optJSONObject(i) else null
            if (line == null) {
                views.setViewVisibility(rowIds[i], View.GONE)
            } else {
                views.setViewVisibility(rowIds[i], View.VISIBLE)
                views.setTextViewText(rowLabelIds[i], line.optString("label"))
                views.setTextViewText(rowValueIds[i], line.optString("value"))
            }
        }

        // 快速记账按钮：打开 App 并直接弹出记账表单。
        val quickAdd = content?.optBoolean("quickAdd") == true || kind == "quickAdd"
        if (quickAdd) {
            views.setViewVisibility(R.id.widget_add_button, View.VISIBLE)
            views.setTextViewText(
                R.id.widget_add_button,
                context.getString(R.string.widget_quick_add_action),
            )
            views.setTextColor(R.id.widget_add_button, accent)
            views.setOnClickPendingIntent(
                R.id.widget_add_button,
                openAppIntent(context, "quick_add"),
            )
        } else {
            views.setViewVisibility(R.id.widget_add_button, View.GONE)
        }

        views.setOnClickPendingIntent(R.id.widget_root, openAppIntent(context, null))
        return views
    }

    private fun openAppIntent(context: Context, action: String?): PendingIntent {
        val intent = Intent(context, MainActivity::class.java).apply {
            flags = Intent.FLAG_ACTIVITY_NEW_TASK or
                Intent.FLAG_ACTIVITY_CLEAR_TOP or
                Intent.FLAG_ACTIVITY_SINGLE_TOP
            if (action != null) putExtra(MainActivity.EXTRA_WIDGET_ACTION, action)
        }
        return PendingIntent.getActivity(
            context,
            if (action == null) 4101 else 4102,
            intent,
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
        )
    }
}
