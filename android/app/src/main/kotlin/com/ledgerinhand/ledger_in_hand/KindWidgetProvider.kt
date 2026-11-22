package com.ledgerinhand.ledger_in_hand

import android.appwidget.AppWidgetManager
import android.appwidget.AppWidgetProvider
import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.os.Bundle

/** 8 类桌面小组件共用基类：kind 与 Dart 端 WidgetKind.name 一致。 */
abstract class KindWidgetProvider : AppWidgetProvider() {
    abstract val kind: String

    override fun onUpdate(
        context: Context,
        appWidgetManager: AppWidgetManager,
        appWidgetIds: IntArray,
    ) {
        appWidgetIds.forEach { render(context, appWidgetManager, it) }
    }

    override fun onAppWidgetOptionsChanged(
        context: Context,
        appWidgetManager: AppWidgetManager,
        appWidgetId: Int,
        newOptions: Bundle,
    ) {
        // 用户调整尺寸后按最新网格重新选择规格。
        render(context, appWidgetManager, appWidgetId)
    }

    private fun render(context: Context, manager: AppWidgetManager, id: Int) {
        val options = manager.getAppWidgetOptions(id)
        val spec = WidgetSpecs.fromSize(
            options.getInt(AppWidgetManager.OPTION_APPWIDGET_MIN_WIDTH),
            options.getInt(AppWidgetManager.OPTION_APPWIDGET_MIN_HEIGHT),
        )
        manager.updateAppWidget(id, WidgetRenderer.build(context, kind, spec))
    }
}

class CashflowWidgetProvider : KindWidgetProvider() {
    override val kind = "cashflow"
}

class NetWorthWidgetProvider : KindWidgetProvider() {
    override val kind = "netWorth"
}

class QuickAddWidgetProvider : KindWidgetProvider() {
    override val kind = "quickAdd"
}

class BudgetWidgetProvider : KindWidgetProvider() {
    override val kind = "budget"
}

class RecentWidgetProvider : KindWidgetProvider() {
    override val kind = "recent"
}

class DashboardWidgetProvider : KindWidgetProvider() {
    override val kind = "dashboard"
}

class PaceWidgetProvider : KindWidgetProvider() {
    override val kind = "pace"
}

class StreakWidgetProvider : KindWidgetProvider() {
    override val kind = "streak"
}

object LedgerWidgets {
    val providers = listOf(
        CashflowWidgetProvider::class.java,
        NetWorthWidgetProvider::class.java,
        QuickAddWidgetProvider::class.java,
        BudgetWidgetProvider::class.java,
        RecentWidgetProvider::class.java,
        DashboardWidgetProvider::class.java,
        PaceWidgetProvider::class.java,
        StreakWidgetProvider::class.java,
    )

    /** 数据变化后刷新桌面上已添加的全部小组件。 */
    fun updateAll(context: Context) {
        val manager = AppWidgetManager.getInstance(context)
        providers.forEach { cls ->
            val ids = manager.getAppWidgetIds(ComponentName(context, cls))
            if (ids.isNotEmpty()) {
                val intent = Intent(context, cls).apply {
                    action = AppWidgetManager.ACTION_APPWIDGET_UPDATE
                    putExtra(AppWidgetManager.EXTRA_APPWIDGET_IDS, ids)
                }
                context.sendBroadcast(intent)
            }
        }
    }
}
