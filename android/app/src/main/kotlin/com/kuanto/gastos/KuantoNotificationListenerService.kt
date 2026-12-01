package com.kuanto.gastos

import android.app.Notification
import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.os.Handler
import android.os.Looper
import android.provider.Settings
import android.service.notification.NotificationListenerService
import android.service.notification.StatusBarNotification
import org.json.JSONArray
import org.json.JSONObject

class KuantoNotificationListenerService : NotificationListenerService() {

    override fun onNotificationPosted(sbn: StatusBarNotification?) {
        if (sbn == null) return
        val packageName = sbn.packageName ?: return
        if (!BANK_PACKAGES.contains(packageName)) return

        val extras = sbn.notification?.extras ?: return
        val title = extras.getCharSequence(Notification.EXTRA_TITLE)?.toString()?.trim().orEmpty()
        val text = (
            extras.getCharSequence(Notification.EXTRA_BIG_TEXT)
                ?: extras.getCharSequence(Notification.EXTRA_TEXT)
            )?.toString()?.trim().orEmpty()

        if (title.isEmpty() && text.isEmpty()) return

        val payload = mapOf<String, Any?>(
            "packageName" to packageName,
            "title" to title,
            "text" to text,
            "timestampMs" to sbn.postTime,
        )

        val listener = liveListener
        if (listener != null) {
            mainHandler.post { listener.invoke(payload) }
        } else {
            enqueuePending(applicationContext, payload)
        }
    }

    companion object {
        private const val PREFS_NAME = "kuanto_notification_listener_prefs"
        private const val KEY_PENDING = "pending_notifications"
        private const val MAX_PENDING = 50

        val BANK_PACKAGES: Set<String> = setOf(
            "com.nu.production",
            "br.com.intermedium",
            "com.itau",
            "com.itau.pers",
            "com.itaucard.activity",
            "com.bradesco",
            "com.bradesco.cartoes",
            "com.santander.app",
            "br.com.santander.way",
            "br.com.bb.android",
            "br.com.bb.ourocard",
            "br.com.gabba.Caixa",
            "com.c6bank.app",
            "com.mercadopago.wallet",
            "com.picpay",
            "br.com.xp.carteira",
            "br.com.uol.ps.myaccount",
            "com.btg.pactual.digital.mobile",
        )

        private val mainHandler = Handler(Looper.getMainLooper())

        @Volatile
        private var liveListener: ((Map<String, Any?>) -> Unit)? = null

        fun setLiveListener(listener: ((Map<String, Any?>) -> Unit)?) {
            liveListener = listener
        }

        fun isNotificationAccessEnabled(context: Context): Boolean {
            val enabled = Settings.Secure.getString(
                context.contentResolver,
                "enabled_notification_listeners",
            ) ?: return false
            val component = ComponentName(
                context,
                KuantoNotificationListenerService::class.java,
            ).flattenToString()
            return enabled.split(":").any { entry ->
                entry.equals(component, ignoreCase = true) ||
                    entry.startsWith("${context.packageName}/")
            }
        }

        fun openNotificationListenerSettings(context: Context) {
            val intent = Intent(Settings.ACTION_NOTIFICATION_LISTENER_SETTINGS).apply {
                addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
            }
            context.startActivity(intent)
        }

        @Synchronized
        fun enqueuePending(context: Context, payload: Map<String, Any?>) {
            val prefs = context.getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)
            val raw = prefs.getString(KEY_PENDING, "[]") ?: "[]"
            val array = try {
                JSONArray(raw)
            } catch (_: Exception) {
                JSONArray()
            }

            val obj = JSONObject().apply {
                put("packageName", payload["packageName"] as? String ?: "")
                put("title", payload["title"] as? String ?: "")
                put("text", payload["text"] as? String ?: "")
                put("timestampMs", (payload["timestampMs"] as? Number)?.toLong() ?: System.currentTimeMillis())
            }
            array.put(obj)

            val trimmed = JSONArray()
            val start = (array.length() - MAX_PENDING).coerceAtLeast(0)
            for (i in start until array.length()) {
                trimmed.put(array.get(i))
            }
            prefs.edit().putString(KEY_PENDING, trimmed.toString()).apply()
        }

        @Synchronized
        fun consumePendingNotifications(context: Context): List<Map<String, Any?>> {
            val prefs = context.getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)
            val raw = prefs.getString(KEY_PENDING, null) ?: return emptyList()
            prefs.edit().remove(KEY_PENDING).apply()

            val array = try {
                JSONArray(raw)
            } catch (_: Exception) {
                return emptyList()
            }

            val list = ArrayList<Map<String, Any?>>(array.length())
            for (i in 0 until array.length()) {
                val obj = array.optJSONObject(i) ?: continue
                list.add(
                    mapOf(
                        "packageName" to obj.optString("packageName", ""),
                        "title" to obj.optString("title", ""),
                        "text" to obj.optString("text", ""),
                        "timestampMs" to obj.optLong("timestampMs", System.currentTimeMillis()),
                    ),
                )
            }
            return list
        }
    }
}
