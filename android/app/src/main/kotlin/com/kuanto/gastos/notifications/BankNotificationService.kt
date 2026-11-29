package com.kuanto.gastos.notifications

import android.service.notification.NotificationListenerService
import android.service.notification.StatusBarNotification
import android.util.Log

/**
 * Serviço de escuta de notificações bancárias brasileiras.
 *
 * - É um opt-in estrito ([BankNotificationStore.isEnabled]).
 * - Processa apenas notificações de apps bancários em allowlist.
 * - Ignora notificações promocionais/resumidas e que não contenham valor.
 * - Nunca loga conteúdo financeiro.
 */
class BankNotificationService : NotificationListenerService() {

    companion object {
        // Pacotes bancários brasileiros suportados.
        private val ALLOWED_PACKAGES = setOf(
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

        private const val TAG = "BankNotificationSvc"

        // Callback em memória para notificar o app quando estiver aberto.
        @Volatile
        var liveCallback: ((Map<String, Any?>) -> Unit)? = null
    }

    override fun onNotificationPosted(sbn: StatusBarNotification?) {
        super.onNotificationPosted(sbn)
        if (sbn == null) return

        if (!BankNotificationStore.isEnabled(applicationContext)) return

        val packageName = sbn.packageName ?: return
        if (!ALLOWED_PACKAGES.contains(packageName)) return

        // Ignora notificações de grupo/resumo.
        if ((sbn.notification?.flags ?: 0) and android.app.Notification.FLAG_GROUP_SUMMARY != 0) {
            return
        }

        val title = sbn.notification?.extras
            ?.getString(android.app.Notification.EXTRA_TITLE) ?: ""
        val text = sbn.notification?.extras
            ?.getCharSequence(android.app.Notification.EXTRA_TEXT)?.toString() ?: ""
        val bigText = sbn.notification?.extras
            ?.getCharSequence(android.app.Notification.EXTRA_BIG_TEXT)?.toString() ?: ""

        val fullText = buildString {
            if (title.isNotBlank()) append(title).append(" ")
            if (text.isNotBlank()) append(text).append(" ")
            if (bigText.isNotBlank()) append(bigText)
        }.trim()

        if (fullText.isBlank()) return
        if (!containsMoneyValue(fullText)) return

        // Armazena localmente (ignora se for duplicata recente).
        val inserted = BankNotificationStore.enqueue(applicationContext, packageName, title, fullText)
        if (!inserted) return

        // Notifica o app em segundo plano, se houver listener ativo.
        val payload = mapOf(
            "packageName" to packageName,
            "title" to title,
            "text" to fullText,
            "capturedAt" to System.currentTimeMillis(),
        )
        try {
            liveCallback?.invoke(payload)
        } catch (e: Exception) {
            Log.w(TAG, "Falha ao notificar listener vivo")
        }
    }

    override fun onNotificationRemoved(sbn: StatusBarNotification?) {
        super.onNotificationRemoved(sbn)
    }

    /** Verifica de forma simples se há algum valor monetário brasileiro no texto. */
    private fun containsMoneyValue(text: String): Boolean {
        val lowered = text.lowercase()
        if (!lowered.contains("r$")) return false
        return Regex("""r\$\s*[\d.,]+""").containsMatchIn(lowered)
    }
}
