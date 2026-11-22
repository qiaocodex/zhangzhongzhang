package com.ledgerinhand.ledger_in_hand

import android.content.Context
import android.graphics.Bitmap
import android.os.Handler
import android.os.Looper
import io.flutter.plugin.common.MethodChannel
import org.json.JSONArray
import org.json.JSONObject
import java.io.File
import java.io.FileOutputStream
import java.util.UUID

private const val MAX_PENDING_CAPTURES = 50

data class AutoCaptureItem(
    val id: String,
    val text: String,
    val path: String?,
    val source: String,
    val createdAt: Long,
) {
    fun toMap(): HashMap<String, Any?> = hashMapOf(
        "id" to id,
        "text" to text,
        "path" to path,
        "bytes" to null,
        "source" to source,
        "createdAt" to createdAt,
    )

    fun toJson(): JSONObject = JSONObject().apply {
        put("id", id)
        put("text", text)
        put("path", path ?: JSONObject.NULL)
        put("source", source)
        put("createdAt", createdAt)
    }

    companion object {
        fun fromJson(json: JSONObject): AutoCaptureItem = AutoCaptureItem(
            id = json.getString("id"),
            text = json.optString("text"),
            path = if (json.isNull("path")) null else json.optString("path"),
            source = json.optString("source", "android"),
            createdAt = json.optLong("createdAt", System.currentTimeMillis()),
        )
    }
}

object AutoCaptureStore {
    @Synchronized
    fun add(
        context: Context,
        text: String,
        source: String,
        bitmap: Bitmap? = null,
    ): AutoCaptureItem {
        val appContext = context.applicationContext
        val createdAt = System.currentTimeMillis()
        val id = "capture_${createdAt}_${UUID.randomUUID()}"
        var path: String? = null
        if (bitmap != null) {
            val image = File(directory(appContext), "$id.png")
            try {
                FileOutputStream(image).use { output ->
                    if (bitmap.compress(Bitmap.CompressFormat.PNG, 100, output)) {
                        path = image.absolutePath
                    }
                }
            } catch (_: Exception) {
                image.delete()
            }
        }
        val item = AutoCaptureItem(id, text, path, source, createdAt)
        val items = read(appContext).toMutableList()
        items.add(0, item)
        while (items.size > MAX_PENDING_CAPTURES) {
            deleteImage(appContext, items.removeAt(items.lastIndex).path)
        }
        write(appContext, items)
        return item
    }

    @Synchronized
    fun pending(context: Context): List<HashMap<String, Any?>> =
        read(context.applicationContext).map { it.toMap() }

    @Synchronized
    fun consume(context: Context, ids: Set<String>) {
        if (ids.isEmpty()) return
        val appContext = context.applicationContext
        val current = read(appContext)
        val remaining = current.filter { item ->
            val remove = item.id in ids
            if (remove) deleteImage(appContext, item.path)
            !remove
        }
        if (remaining.size != current.size) write(appContext, remaining)
    }

    private fun directory(context: Context): File =
        File(context.filesDir, "auto_capture").apply { mkdirs() }

    private fun queueFile(context: Context): File = File(directory(context), "queue.json")

    private fun read(context: Context): List<AutoCaptureItem> {
        val file = queueFile(context)
        if (!file.exists()) return emptyList()
        return try {
            val array = JSONArray(file.readText())
            buildList {
                for (index in 0 until array.length()) {
                    add(AutoCaptureItem.fromJson(array.getJSONObject(index)))
                }
            }
        } catch (_: Exception) {
            emptyList()
        }
    }

    private fun write(context: Context, items: List<AutoCaptureItem>) {
        val array = JSONArray()
        items.forEach { array.put(it.toJson()) }
        val file = queueFile(context)
        val temporary = File(file.parentFile, "queue.json.tmp")
        temporary.writeText(array.toString())
        if (!temporary.renameTo(file)) {
            file.writeText(array.toString())
            temporary.delete()
        }
    }

    private fun deleteImage(context: Context, path: String?) {
        if (path.isNullOrEmpty()) return
        val root = directory(context).canonicalPath
        val image = File(path)
        if (image.canonicalPath.startsWith("$root${File.separator}")) image.delete()
    }
}

object AutoCapturePreferences {
    private const val preferencesName = "auto_capture"
    private const val providersKey = "providers"
    val defaultProviders = setOf("alipay", "wechat", "unionpay")

    fun providers(context: Context): Set<String> =
        context.getSharedPreferences(preferencesName, Context.MODE_PRIVATE)
            .getStringSet(providersKey, defaultProviders)
            ?.toSet()
            ?: defaultProviders

    fun setProviders(context: Context, providers: Set<String>) {
        val allowed = providers.filter { it in defaultProviders }.toSet()
        context.getSharedPreferences(preferencesName, Context.MODE_PRIVATE)
            .edit()
            .putStringSet(providersKey, allowed)
            .apply()
    }
}

object AutoCaptureBridge {
    private val handler = Handler(Looper.getMainLooper())
    private var channel: MethodChannel? = null

    fun attach(channel: MethodChannel) {
        this.channel = channel
    }

    fun detach(channel: MethodChannel) {
        if (this.channel === channel) this.channel = null
    }

    fun captureAdded(item: AutoCaptureItem) {
        handler.post { channel?.invokeMethod("captureAdded", item.toMap()) }
    }
}
