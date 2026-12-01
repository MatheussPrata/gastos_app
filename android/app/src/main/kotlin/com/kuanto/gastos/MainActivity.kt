package com.kuanto.gastos

import android.appwidget.AppWidgetManager
import android.content.ComponentName
import android.content.Intent
import android.content.pm.PackageManager
import android.net.Uri
import android.os.Build
import android.os.Bundle
import android.provider.OpenableColumns
import com.kuanto.gastos.speech.SpeechRecognizerHandler
import com.kuanto.gastos.widgets.ChartWidgetProvider
import com.kuanto.gastos.widgets.MonthlySummaryWidgetProvider
import com.kuanto.gastos.widgets.QuickAddWidgetProvider
import com.kuanto.gastos.widgets.UpcomingBillsWidgetProvider
import com.kuanto.gastos.widgets.WidgetPrefs
import io.flutter.embedding.android.FlutterFragmentActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.EventChannel
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterFragmentActivity() {

    private var widgetChannel: MethodChannel? = null
    private var pendingWidgetAction: Map<String, String?>? = null
    private var speechChannel: MethodChannel? = null
    private var speechEventChannel: EventChannel? = null
    private var speechEventSink: EventChannel.EventSink? = null
    private var speechHandler: SpeechRecognizerHandler? = null
    private var pendingSpeechResult: Map<String, Any?>? = null

    private var shareMethodChannel: MethodChannel? = null
    private var pendingSharedPayload: Map<String, Any?>? = null
    private var notificationListenerChannel: MethodChannel? = null

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        captureWidgetIntent(intent)
        captureShareIntent(intent)
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        setIntent(intent)
        if (isShareIntent(intent)) {
            handleShareIntent(intent)
            return
        }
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
        setupShareIntentChannel(flutterEngine)
        setupNotificationListenerChannel(flutterEngine)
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

    private fun setupShareIntentChannel(flutterEngine: FlutterEngine) {
        val methodChannel = MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            "com.kuanto.gastos/share_intent",
        )
        shareMethodChannel = methodChannel

        methodChannel.setMethodCallHandler { call, result ->
            when (call.method) {
                "consumeInitialSharedContent" -> {
                    val payload = pendingSharedPayload
                    pendingSharedPayload = null
                    result.success(payload)
                }

                else -> result.notImplemented()
            }
        }
    }

    private fun setupNotificationListenerChannel(flutterEngine: FlutterEngine) {
        val channel = MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            "com.kuanto.gastos/notifications_listener",
        )
        notificationListenerChannel = channel

        KuantoNotificationListenerService.setLiveListener { payload ->
            notificationListenerChannel?.invokeMethod("onNotificationCaptured", payload)
        }

        channel.setMethodCallHandler { call, result ->
            when (call.method) {
                "isEnabled" -> {
                    result.success(
                        KuantoNotificationListenerService.isNotificationAccessEnabled(applicationContext),
                    )
                }

                "openSettings" -> {
                    KuantoNotificationListenerService.openNotificationListenerSettings(this)
                    result.success(true)
                }

                "consumePendingNotifications" -> {
                    result.success(
                        KuantoNotificationListenerService.consumePendingNotifications(applicationContext),
                    )
                }

                else -> result.notImplemented()
            }
        }
    }

    override fun onDestroy() {
        KuantoNotificationListenerService.setLiveListener(null)
        speechHandler?.cancel()
        speechEventSink = null
        super.onDestroy()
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

    private fun isShareIntent(intent: Intent?): Boolean {
        return intent != null && intent.action == Intent.ACTION_SEND
    }

    private fun captureShareIntent(intent: Intent?) {
        if (!isShareIntent(intent)) return
        pendingSharedPayload = extractSharedPayload(intent!!)
    }

    private fun handleShareIntent(intent: Intent) {
        val payload = extractSharedPayload(intent)
        val channel = shareMethodChannel
        if (channel != null) {
            channel.invokeMethod("onSharedContent", payload)
        } else {
            pendingSharedPayload = payload
        }
    }

    private fun extractSharedPayload(intent: Intent): Map<String, Any?> {
        val subject = intent.getStringExtra(Intent.EXTRA_SUBJECT) ?: ""
        val text = intent.getStringExtra(Intent.EXTRA_TEXT) ?: ""
        val mimeType = intent.type ?: "text/plain"
        val streamUri = extractStreamUri(intent)
        val fileName = streamUri?.let { resolveDisplayName(it) } ?: ""
        val filePath = streamUri?.let { copyStreamToCache(it, fileName, mimeType) } ?: ""
        return mapOf(
            "subject" to subject,
            "text" to text,
            "mimeType" to mimeType,
            "fileName" to fileName,
            "filePath" to filePath,
        )
    }

    private fun copyStreamToCache(uri: Uri, fileName: String, mimeType: String): String? {
        return try {
            val dir = java.io.File(cacheDir, "shared_imports")
            if (!dir.exists()) dir.mkdirs()
            val safeName = fileName
                .ifBlank {
                    if (mimeType == "application/pdf") "shared_${System.currentTimeMillis()}.pdf"
                    else "shared_${System.currentTimeMillis()}.bin"
                }
                .replace(Regex("""[^a-zA-Z0-9._-]"""), "_")
            val outFile = java.io.File(dir, "${System.currentTimeMillis()}_$safeName")
            val maxBytes = 10L * 1024L * 1024L // 10 MB
            var total = 0L
            contentResolver.openInputStream(uri)?.use { input ->
                outFile.outputStream().use { output ->
                    val buffer = ByteArray(8192)
                    while (true) {
                        val read = input.read(buffer)
                        if (read <= 0) break
                        total += read
                        if (total > maxBytes) {
                            outFile.delete()
                            return null
                        }
                        output.write(buffer, 0, read)
                    }
                }
            } ?: return null
            outFile.absolutePath
        } catch (_: Exception) {
            null
        }
    }

    @Suppress("DEPRECATION")
    private fun extractStreamUri(intent: Intent): Uri? {
        return try {
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
                intent.getParcelableExtra(Intent.EXTRA_STREAM, Uri::class.java)
            } else {
                intent.getParcelableExtra(Intent.EXTRA_STREAM) as? Uri
            }
        } catch (_: Exception) {
            null
        }
    }

    private fun resolveDisplayName(uri: Uri): String? {
        return try {
            contentResolver.query(uri, arrayOf(OpenableColumns.DISPLAY_NAME), null, null, null)
                ?.use { cursor ->
                    if (cursor.moveToFirst()) {
                        val idx = cursor.getColumnIndex(OpenableColumns.DISPLAY_NAME)
                        if (idx >= 0) cursor.getString(idx) else null
                    } else {
                        null
                    }
                }
        } catch (_: Exception) {
            null
        }
    }
}
