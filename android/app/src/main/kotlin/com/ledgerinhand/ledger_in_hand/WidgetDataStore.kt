package com.ledgerinhand.ledger_in_hand

import android.content.Context
import org.json.JSONObject
import java.io.File

/** 小组件快照的本地持久化：Flutter 写入，AppWidgetProvider 读取。 */
object WidgetDataStore {
    private const val FILE_NAME = "widget_data.json"

    fun write(context: Context, snapshot: String) {
        try {
            File(context.applicationContext.filesDir, FILE_NAME).writeText(snapshot)
        } catch (_: Exception) {
            // 写入失败时保留旧快照，避免桌面出现空白。
        }
    }

    fun read(context: Context): JSONObject? {
        return try {
            val file = File(context.applicationContext.filesDir, FILE_NAME)
            if (!file.exists()) null else JSONObject(file.readText())
        } catch (_: Exception) {
            null
        }
    }

    fun content(snapshot: JSONObject?, kind: String): JSONObject? =
        snapshot?.optJSONObject("widgets")?.optJSONObject(kind)
}
