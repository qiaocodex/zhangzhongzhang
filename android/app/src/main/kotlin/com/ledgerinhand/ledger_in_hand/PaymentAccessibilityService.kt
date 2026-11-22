package com.ledgerinhand.ledger_in_hand

import android.accessibilityservice.AccessibilityService
import android.accessibilityservice.AccessibilityService.ScreenshotResult
import android.accessibilityservice.AccessibilityService.TakeScreenshotCallback
import android.graphics.Bitmap
import android.os.Build
import android.os.Handler
import android.os.Looper
import android.view.Display
import android.view.accessibility.AccessibilityEvent
import android.view.accessibility.AccessibilityNodeInfo
import java.util.concurrent.Executor

class PaymentAccessibilityService : AccessibilityService() {
    private val mainHandler = Handler(Looper.getMainLooper())
    private val mainExecutor = Executor { command -> mainHandler.post(command) }
    private var screenshotInFlight = false
    private var lastSignature = ""
    private var lastCapturedAt = 0L

    override fun onAccessibilityEvent(event: AccessibilityEvent?) {
        if (event == null) return
        if (event.eventType != AccessibilityEvent.TYPE_WINDOW_STATE_CHANGED &&
            event.eventType != AccessibilityEvent.TYPE_WINDOW_CONTENT_CHANGED
        ) return
        val packageName = event.packageName?.toString() ?: return
        val source = sources[packageName] ?: return
        if (source !in AutoCapturePreferences.providers(this)) return
        val root = rootInActiveWindow ?: return
        val text = readText(root).trim()
        if (text.isEmpty() || !isSuccessfulPayment(text) || !containsAmount(text)) return

        val signature = "$source:${text.replace(WHITESPACE, "")}"
        val now = System.currentTimeMillis()
        if (signature == lastSignature && now - lastCapturedAt < 4000) return
        lastSignature = signature
        lastCapturedAt = now

        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.R) {
            captureScreenshot(text, source)
        } else {
            persist(text, source, null)
        }
    }

    private fun captureScreenshot(text: String, source: String) {
        if (screenshotInFlight) return
        screenshotInFlight = true
        try {
            takeScreenshot(
                Display.DEFAULT_DISPLAY,
                mainExecutor,
                object : TakeScreenshotCallback {
                    override fun onSuccess(screenshot: ScreenshotResult) {
                        val bitmap = bitmapFromScreenshot(screenshot)
                        try {
                            persist(text, source, bitmap)
                        } finally {
                            bitmap?.recycle()
                            screenshotInFlight = false
                        }
                    }

                    override fun onFailure(errorCode: Int) {
                        screenshotInFlight = false
                        persist(text, source, null)
                    }
                },
            )
        } catch (_: Exception) {
            screenshotInFlight = false
            persist(text, source, null)
        }
    }

    private fun bitmapFromScreenshot(screenshot: ScreenshotResult): Bitmap? {
        return try {
            screenshot.javaClass.getMethod("getBitmap").invoke(screenshot) as? Bitmap
        } catch (_: Exception) {
            null
        }
    }

    private fun persist(text: String, source: String, bitmap: Bitmap?) {
        val item = AutoCaptureStore.add(this, text, source, bitmap)
        AutoCaptureBridge.captureAdded(item)
    }

    private fun readText(root: AccessibilityNodeInfo): String {
        val lines = mutableListOf<String>()
        fun visit(node: AccessibilityNodeInfo, depth: Int) {
            if (depth > 80 || lines.size >= 500) return
            node.text?.toString()?.trim()?.takeIf { it.isNotEmpty() }?.let(lines::add)
            node.contentDescription?.toString()?.trim()?.takeIf { it.isNotEmpty() }?.let(lines::add)
            for (index in 0 until node.childCount) {
                val child = node.getChild(index) ?: continue
                try {
                    visit(child, depth + 1)
                } finally {
                    child.recycle()
                }
            }
        }
        visit(root, 0)
        return lines.joinToString("\n").take(24000)
    }

    private fun isSuccessfulPayment(text: String): Boolean =
        SUCCESS_KEYWORDS.any { text.contains(it, ignoreCase = true) }

    private fun containsAmount(text: String): Boolean = AMOUNT_PATTERNS.any { it.containsMatchIn(text) }

    override fun onInterrupt() = Unit

    override fun onDestroy() {
        screenshotInFlight = false
        super.onDestroy()
    }

    companion object {
        private val WHITESPACE = Regex("\\s+")
        private val sources = mapOf(
            "com.eg.android.AlipayGphone" to "alipay",
            "com.tencent.mm" to "wechat",
            "com.unionpay" to "unionpay",
        )
        private val SUCCESS_KEYWORDS = listOf(
            "支付成功", "付款成功", "交易成功", "收款成功", "支付完成",
            "转账成功", "退款成功", "充值成功", "payment successful", "paid successfully",
        )
        private val AMOUNT_PATTERNS = listOf(
            Regex("(?:实付(?:金额)?|实际支付|付款金额|支付金额|交易金额|订单金额|金额|总计|合计)\\s*[:：]?\\s*(?:人民币|rmb|cny)?\\s*[¥￥$€£]?\\s*\\d[\\d,]*(?:\\.\\d{1,2})?", RegexOption.IGNORE_CASE),
            Regex("[¥￥$€£]\\s*\\d[\\d,]*(?:\\.\\d{1,2})?"),
            Regex("\\d[\\d,]*(?:\\.\\d{1,2})?\\s*(?:元|块钱|rmb|cny)", RegexOption.IGNORE_CASE),
            Regex("(?<![\\d.])\\d[\\d,]*\\.\\d{1,2}(?![\\d.])"),
        )
    }
}
