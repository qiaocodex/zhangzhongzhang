package com.ledgerinhand.ledger_in_hand

import android.content.ComponentName
import android.content.Intent
import android.provider.Settings
import io.flutter.embedding.android.FlutterFragmentActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterFragmentActivity() {
    private var autoCaptureChannel: MethodChannel? = null
    private var widgetsChannel: MethodChannel? = null
    private var pendingWidgetAction: String? = null

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        // 冷启动：桌面小组件可能携带启动动作（如快速记账）。
        pendingWidgetAction = intent?.getStringExtra(EXTRA_WIDGET_ACTION)
        setupWidgetsChannel(flutterEngine)
        val channel = MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            AUTO_CAPTURE_CHANNEL,
        )
        autoCaptureChannel = channel
        AutoCaptureBridge.attach(channel)
        channel.setMethodCallHandler { call, result ->
            when (call.method) {
                "isSupported" -> result.success(true)
                "isEnabled" -> result.success(isAccessibilityEnabled())
                "pending" -> result.success(AutoCaptureStore.pending(this))
                "consume" -> {
                    val ids = call.argument<List<String>>("ids")?.toSet()
                        ?: call.argument<String>("id")?.let(::setOf)
                        .orEmpty()
                    AutoCaptureStore.consume(this, ids)
                    result.success(null)
                }
                "openSettings" -> {
                    startActivity(Intent(Settings.ACTION_ACCESSIBILITY_SETTINGS))
                    result.success(null)
                }
                "setProviders" -> {
                    val providers = call.argument<List<String>>("providers")?.toSet().orEmpty()
                    AutoCapturePreferences.setProviders(this, providers)
                    result.success(null)
                }
                else -> result.notImplemented()
            }
        }
    }

    override fun cleanUpFlutterEngine(flutterEngine: FlutterEngine) {
        autoCaptureChannel?.let {
            it.setMethodCallHandler(null)
            AutoCaptureBridge.detach(it)
        }
        autoCaptureChannel = null
        widgetsChannel?.setMethodCallHandler(null)
        widgetsChannel = null
        super.cleanUpFlutterEngine(flutterEngine)
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        setIntent(intent)
        val action = intent.getStringExtra(EXTRA_WIDGET_ACTION) ?: return
        intent.removeExtra(EXTRA_WIDGET_ACTION)
        pendingWidgetAction = action
        // 应用已在运行时，直接通知 Dart 侧处理。
        widgetsChannel?.invokeMethod("launchAction", action)
    }

    private fun setupWidgetsChannel(flutterEngine: FlutterEngine) {
        val channel = MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            WIDGET_CHANNEL,
        )
        widgetsChannel = channel
        channel.setMethodCallHandler { call, result ->
            when (call.method) {
                "update" -> {
                    val snapshot = call.argument<String>("snapshot")
                    if (snapshot.isNullOrBlank()) {
                        result.error("invalid_snapshot", "snapshot is empty", null)
                    } else {
                        WidgetDataStore.write(this, snapshot)
                        LedgerWidgets.updateAll(this)
                        result.success(true)
                    }
                }
                "consumeLaunchAction" -> {
                    val action = pendingWidgetAction
                        ?: intent?.getStringExtra(EXTRA_WIDGET_ACTION)
                    pendingWidgetAction = null
                    intent?.removeExtra(EXTRA_WIDGET_ACTION)
                    result.success(action)
                }
                else -> result.notImplemented()
            }
        }
    }

    private fun isAccessibilityEnabled(): Boolean {
        if (Settings.Secure.getInt(contentResolver, Settings.Secure.ACCESSIBILITY_ENABLED, 0) != 1) {
            return false
        }
        val expected = ComponentName(this, PaymentAccessibilityService::class.java)
        val enabled = Settings.Secure.getString(
            contentResolver,
            Settings.Secure.ENABLED_ACCESSIBILITY_SERVICES,
        ).orEmpty()
        return enabled.split(':').any { component ->
            ComponentName.unflattenFromString(component)?.let {
                it.packageName == expected.packageName && it.className == expected.className
            } == true
        }
    }

    companion object {
        private const val AUTO_CAPTURE_CHANNEL = "ledger_in_hand/auto_capture"
        private const val WIDGET_CHANNEL = "ledger_in_hand/widgets"
        const val EXTRA_WIDGET_ACTION = "widget_action"
    }
}
