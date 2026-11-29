package com.kuanto.gastos

import android.appwidget.AppWidgetManager
import android.content.ComponentName
import android.content.Intent
import android.content.pm.PackageManager
import android.os.Build
import android.os.Bundle
import com.kuanto.gastos.speech.SpeechRecognizerHandler
import com.kuanto.gastos.widgets.ChartWidgetProvider
import com.kuanto.gastos.widgets.MonthlySummaryWidgetProvider
import com.kuanto.gastos.widgets.QuickAddWidgetProvider
import com.kuanto.gastos.widgets.UpcomingBillsWidgetProvider
import com.kuanto.gastos.widgets.WidgetPrefs
import com.kuanto.gastos.notifications.BankNotificationStore
import com.kuanto.gastos.notifications.BankNotificationService
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.EventChannel
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {

    private var widgetChannel: MethodChannel? = null
    private var pendingWidgetAction: Map<String, String?>? = null
    private var speechChannel: MethodChannel? = null
    private var speechEventChannel: EventChannel? = null
    private var speechEventSink: EventChannel.EventSink? = null
    private var speechHandler: SpeechRecognizerHandler? = null
    private var pendingSpeechResult: Map<String, Any?>? = null

    private var bankMethodChannel: MethodChannel? = null
    private var bankEventChannel: EventChannel? = null
    private var bankEventSink: EventChannel.EventSink? = null

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        captureWidgetIntent(intent)
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        setIntent(intent)
        val action = extractWidgetAction(intent) ?: return
        val channel = widgetChannel
        if (channel != null) {
            channel.invokeMethod("onWidgetAction", action)
        } else {
            pendingWidgetAction = action
        }
    }

    override fun onRequestPermissionsResult(
        requestCode: Int,
        permissions: Array<out String>,
        grantResults: IntArray,
    ) {
        super.onRequestPermissionsResult(requestCode, permissions, grantResults)
        if (requestCode == SpeechRecognizerHandler.RECORD_AUDIO_REQUEST_CODE) {
            val granted = grantResults.isNotEmpty() &&
                grantResults[0] == PackageManager.PERMISSION_GRANTED
            val channel = speechChannel
            if (channel != null) {
                channel.invokeMethod("onPermissionResult", granted)
            } else {
                pendingSpeechResult = mapOf("event" to "onPermissionResult", "value" to granted)
            }
        }
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        val channel = MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            "com.kuanto.gastos/widgets",
        )
        widgetChannel = channel

        channel.setMethodCallHandler { call, result ->
            when (call.method) {
                "updateWidgetData" -> {
                    val payload = call.argument<String>("payload")
                    if (payload == null) {
                        result.error("INVALID_ARGS", "payload is required", null)
                        return@setMethodCallHandler
                    }
                    WidgetPrefs.savePayload(applicationContext, payload)
                    WidgetPrefs.updateAllWidgets(applicationContext)
                    result.success(true)
                }

                "setHideValues" -> {
                    val hide = call.argument<Boolean>("hide") ?: false
                    WidgetPrefs.setHideValues(applicationContext, hide)
                    WidgetPrefs.updateAllWidgets(applicationContext)
                    result.success(true)
                }

                "getHideValues" -> {
                    result.success(WidgetPrefs.isHideValues(applicationContext))
                }

                "consumeInitialAction" -> {
                    val action = pendingWidgetAction
                    pendingWidgetAction = null
                    result.success(action)
                }

                "getActiveChartWidgets" -> {
                    val manager = AppWidgetManager.getInstance(applicationContext)
                    val ids = manager.getAppWidgetIds(
                        ComponentName(applicationContext, ChartWidgetProvider::class.java),
                    )
                    val list = ids.map { id ->
                        mapOf(
                            "widgetId" to id,
                            "chartType" to WidgetPrefs.getChartType(applicationContext, id),
                            "period" to WidgetPrefs.getChartPeriod(applicationContext, id),
                        )
                    }
                    result.success(list)
                }

                "configureChartWidget" -> {
                    val widgetId = call.argument<Int>("widgetId")
                    val chartType = call.argument<String>("chartType")
                    val period = call.argument<String>("period")
                    if (widgetId == null || chartType == null || period == null) {
                        result.error("INVALID_ARGS", "widgetId, chartType and period are required", null)
                        return@setMethodCallHandler
                    }
                    WidgetPrefs.saveChartConfig(applicationContext, widgetId, chartType, period)
                    ChartWidgetProvider.updateWidget(
                        applicationContext,
                        AppWidgetManager.getInstance(applicationContext),
                        widgetId,
                    )
                    result.success(true)
                }

                "isPinWidgetSupported" -> {
                    val supported = Build.VERSION.SDK_INT >= Build.VERSION_CODES.O &&
                        AppWidgetManager.getInstance(applicationContext).isRequestPinAppWidgetSupported
                    result.success(supported)
                }

                "requestPinWidget" -> {
                    val kind = call.argument<String>("kind") ?: ""
                    if (Build.VERSION.SDK_INT < Build.VERSION_CODES.O) {
                        result.success(false)
                        return@setMethodCallHandler
                    }
                    val manager = AppWidgetManager.getInstance(applicationContext)
                    if (!manager.isRequestPinAppWidgetSupported) {
                        result.success(false)
                        return@setMethodCallHandler
                    }
                    val providerClass = when (kind) {
                        "quick_add" -> QuickAddWidgetProvider::class.java
                        "summary" -> MonthlySummaryWidgetProvider::class.java
                        "chart" -> ChartWidgetProvider::class.java
                        "upcoming_bills" -> UpcomingBillsWidgetProvider::class.java
                        else -> null
                    }
                    if (providerClass == null) {
                        result.success(false)
                        return@setMethodCallHandler
                    }
                    val ok = manager.requestPinAppWidget(
                        ComponentName(applicationContext, providerClass),
                        null,
                        null,
                    )
                    result.success(ok)
                }

                else -> result.notImplemented()
            }
        }

        setupSpeechChannel(flutterEngine)
        setupBankChannel(flutterEngine)
    }

    private fun setupSpeechChannel(flutterEngine: FlutterEngine) {
        val methodChannel = MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            "com.kuanto.gastos/speech",
        )
        speechChannel = methodChannel

        speechHandler = SpeechRecognizerHandler(applicationContext) { event, value ->
            val sink = speechEventSink
            if (sink != null) {
                sink.success(mapOf("event" to event, "value" to value))
            } else {
                pendingSpeechResult = mapOf("event" to event, "value" to value)
            }
        }

        methodChannel.setMethodCallHandler { call, result ->
            when (call.method) {
                "isAvailable" -> {
                    result.success(speechHandler?.isAvailable() == true)
                }

                "startListening" -> {
                    val handler = speechHandler ?: return@setMethodCallHandler
                    if (!handler.ensurePermission(this)) {
                        result.success(mapOf("started" to false, "waitingPermission" to true))
                        return@setMethodCallHandler
                    }
                    handler.startListening()
                    result.success(mapOf("started" to true, "waitingPermission" to false))
                }

                "stopListening" -> {
                    speechHandler?.stopListening()
                    result.success(true)
                }

                "cancel" -> {
                    speechHandler?.cancel()
                    result.success(true)
                }

                else -> result.notImplemented()
            }
        }

        val eventChannel = EventChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            "com.kuanto.gastos/speech/events",
        )
        speechEventChannel = eventChannel
        eventChannel.setStreamHandler(object : EventChannel.StreamHandler {
            override fun onListen(arguments: Any?, events: EventChannel.EventSink?) {
                speechEventSink = events
                val pending = pendingSpeechResult
                if (pending != null && events != null) {
                    events.success(pending)
                    pendingSpeechResult = null
                }
            }

            override fun onCancel(arguments: Any?) {
                speechEventSink = null
            }
        })
    }

    private fun setupBankChannel(flutterEngine: FlutterEngine) {
        val methodChannel = MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            "com.kuanto.gastos/bank_notifications",
        )
        bankMethodChannel = methodChannel

        methodChannel.setMethodCallHandler { call, result ->
            when (call.method) {
                "isNotificationAccessEnabled" -> {
                    val enabled = isNotificationAccessEnabled()
                    result.success(enabled)
                }

                "openNotificationAccessSettings" -> {
                    try {
                        val intent = Intent(
                            android.provider.Settings.ACTION_NOTIFICATION_LISTENER_SETTINGS,
                        )
                        intent.addFlags(android.content.Intent.FLAG_ACTIVITY_NEW_TASK)
                        startActivity(intent)
                        result.success(true)
                    } catch (e: Exception) {
                        result.error("OPEN_SETTINGS_ERROR", e.message, null)
                    }
                }

                "isCaptureEnabled" -> {
                    result.success(BankNotificationStore.isEnabled(applicationContext))
                }

                "setCaptureEnabled" -> {
                    val enabled = call.argument<Boolean>("enabled") ?: false
                    BankNotificationStore.setEnabled(applicationContext, enabled)
                    result.success(true)
                }

                "drainPendingNotifications" -> {
                    val items = BankNotificationStore.drain(applicationContext)
                    result.success(items)
                }

                else -> result.notImplemented()
            }
        }

        val eventChannel = EventChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            "com.kuanto.gastos/bank_notifications_events",
        )
        bankEventChannel = eventChannel
        eventChannel.setStreamHandler(object : EventChannel.StreamHandler {
            override fun onListen(arguments: Any?, events: EventChannel.EventSink?) {
                bankEventSink = events
                BankNotificationService.liveCallback = { payload ->
                    runOnUiThread {
                        bankEventSink?.success(payload)
                    }
                }
            }

            override fun onCancel(arguments: Any?) {
                bankEventSink = null
                BankNotificationService.liveCallback = null
            }
        })
    }

    override fun onDestroy() {
        speechHandler?.cancel()
        BankNotificationService.liveCallback = null
        bankEventSink = null
        speechEventSink = null
        super.onDestroy()
    }

    private fun isNotificationAccessEnabled(): Boolean {
        val enabledListeners = android.provider.Settings.Secure.getString(
            contentResolver,
            "enabled_notification_listeners",
        ) ?: return false
        return enabledListeners.contains(packageName)
    }

    private fun captureWidgetIntent(intent: Intent?) {
        val action = extractWidgetAction(intent) ?: return
        pendingWidgetAction = action
    }

    private fun extractWidgetAction(intent: Intent?): Map<String, String?>? {
        if (intent == null || intent.action != WidgetPrefs.ACTION_WIDGET_LAUNCH) return null
        val route = intent.getStringExtra(WidgetPrefs.EXTRA_ROUTE) ?: return null
        return mapOf(
            "route" to route,
            "chartType" to intent.getStringExtra(WidgetPrefs.EXTRA_CHART_TYPE),
            "period" to intent.getStringExtra(WidgetPrefs.EXTRA_PERIOD),
        )
    }
}
