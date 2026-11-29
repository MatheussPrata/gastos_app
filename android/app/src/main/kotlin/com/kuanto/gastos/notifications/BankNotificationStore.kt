package com.kuanto.gastos.notifications

import android.content.Context
import android.content.SharedPreferences
import java.security.MessageDigest
import org.json.JSONArray
import org.json.JSONObject

/**
 * Gerencia o estado opt-in e a fila JSON de notificações bancárias capturadas
 * enquanto o app não está aberto.
 *
 * Todos os dados são mantidos localmente; nenhum conteúdo financeiro é logado.
 */
object BankNotificationStore {

    private const val PREFS_NAME = "kuanto_bank_capture"
    private const val KEY_ENABLED = "bank_capture_enabled"
    private const val KEY_QUEUE = "bank_notification_queue"
    private const val KEY_RECENT_HASHES = "bank_recent_hashes"
    private const val MAX_QUEUE_SIZE = 100
    private const val DEDUP_WINDOW_MS = 60_000L

    private fun prefs(context: Context): SharedPreferences {
        return context.getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)
    }

    /** Opt-in estrito: default false. */
    fun isEnabled(context: Context): Boolean {
        return prefs(context).getBoolean(KEY_ENABLED, false)
    }

    fun setEnabled(context: Context, enabled: Boolean) {
        prefs(context).edit().putBoolean(KEY_ENABLED, enabled).apply()
    }

    /** Adiciona uma notificação bruta à fila se passar pela deduplicação. Retorna true se foi enfileirada. */
    fun enqueue(context: Context, packageName: String, title: String, text: String): Boolean {
        val fingerprint = fingerprintOf(packageName, title, text)
        val now = System.currentTimeMillis()

        synchronized(this) {
            val p = prefs(context)
            val recent = parseRecentHashes(p.getString(KEY_RECENT_HASHES, "[]") ?: "[]")

            // Limpa hashes antigos fora da janela de 60s.
            val fresh = recent.filter { now - it.timestamp <= DEDUP_WINDOW_MS }.toMutableList()
            if (fresh.any { it.hash == fingerprint }) {
                return false
            }
            fresh.add(RecentHash(fingerprint, now))

            val queue = parseQueue(p.getString(KEY_QUEUE, "[]") ?: "[]")
            val item = JSONObject().apply {
                put("packageName", packageName)
                put("title", title)
                put("text", text)
                put("capturedAt", now)
            }
            queue.add(item)
            while (queue.size > MAX_QUEUE_SIZE) {
                queue.removeAt(0)
            }

            p.edit()
                .putString(KEY_QUEUE, JSONArray(queue).toString())
                .putString(KEY_RECENT_HASHES, JSONArray(fresh.map { it.toJson() }).toString())
                .apply()
            return true
        }
    }

    /** Remove e retorna todos os itens da fila. */
    fun drain(context: Context): List<Map<String, Any?>> {
        synchronized(this) {
            val p = prefs(context)
            val queue = parseQueue(p.getString(KEY_QUEUE, "[]") ?: "[]")
            if (queue.isEmpty()) return emptyList()

            p.edit().putString(KEY_QUEUE, "[]").apply()
            return queue.map { item ->
                mapOf(
                    "packageName" to item.optString("packageName"),
                    "title" to item.optString("title"),
                    "text" to item.optString("text"),
                    "capturedAt" to item.optLong("capturedAt"),
                )
            }
        }
    }

    private fun fingerprintOf(packageName: String, title: String, text: String): String {
        val input = "$packageName|$title|$text"
        val digest = MessageDigest.getInstance("SHA-256")
        val bytes = digest.digest(input.toByteArray(Charsets.UTF_8))
        return bytes.joinToString("") { "%02x".format(it) }
    }

    private fun parseQueue(json: String): MutableList<JSONObject> {
        val list = mutableListOf<JSONObject>()
        try {
            val array = JSONArray(json)
            for (i in 0 until array.length()) {
                list.add(array.getJSONObject(i))
            }
        } catch (_: Exception) {
            // Ignora corrupção silenciosamente.
        }
        return list
    }

    private fun parseRecentHashes(json: String): MutableList<RecentHash> {
        val list = mutableListOf<RecentHash>()
        try {
            val array = JSONArray(json)
            for (i in 0 until array.length()) {
                val obj = array.getJSONObject(i)
                list.add(
                    RecentHash(
                        hash = obj.getString("hash"),
                        timestamp = obj.getLong("timestamp"),
                    ),
                )
            }
        } catch (_: Exception) {
            // Ignora corrupção silenciosamente.
        }
        return list
    }

    private data class RecentHash(val hash: String, val timestamp: Long) {
        fun toJson(): JSONObject {
            return JSONObject().apply {
                put("hash", hash)
                put("timestamp", timestamp)
            }
        }
    }
}
