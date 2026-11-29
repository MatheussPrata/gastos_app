package com.kuanto.gastos.speech

import android.Manifest
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.os.Build
import android.os.Bundle
import android.speech.RecognitionListener
import android.speech.RecognizerIntent
import android.speech.SpeechRecognizer
import androidx.core.app.ActivityCompat
import androidx.core.content.ContextCompat
import io.flutter.embedding.android.FlutterActivity
import io.flutter.plugin.common.MethodChannel

/**
 * Encapsula o android.speech.SpeechRecognizer e expõe callbacks para a
 * MainActivity repassar resultados parciais/finais/erros ao Dart.
 */
class SpeechRecognizerHandler(
    private val context: Context,
    private val onEvent: (String, Any?) -> Unit,
) {
    private var recognizer: SpeechRecognizer? = null

    companion object {
        const val RECORD_AUDIO_REQUEST_CODE = 9401
    }

    /**
     * Verifica se o reconhecimento de voz está disponível no dispositivo.
     */
    fun isAvailable(): Boolean {
        return SpeechRecognizer.isRecognitionAvailable(context)
    }

    /**
     * Solicita a permissão RECORD_AUDIO em runtime, se necessário.
     * Retorna true se a permissão já estiver concedida.
     */
    fun ensurePermission(activity: FlutterActivity): Boolean {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.M) return true
        return if (ContextCompat.checkSelfPermission(
                context,
                Manifest.permission.RECORD_AUDIO,
            ) == PackageManager.PERMISSION_GRANTED
        ) {
            true
        } else {
            ActivityCompat.requestPermissions(
                activity,
                arrayOf(Manifest.permission.RECORD_AUDIO),
                RECORD_AUDIO_REQUEST_CODE,
            )
            false
        }
    }

    /**
     * Inicia o reconhecimento de voz em português do Brasil.
     */
    fun startListening() {
        cancel()
        val recognizer = SpeechRecognizer.createSpeechRecognizer(context)
        this.recognizer = recognizer

        val intent = Intent(RecognizerIntent.ACTION_RECOGNIZE_SPEECH).apply {
            putExtra(
                RecognizerIntent.EXTRA_LANGUAGE_MODEL,
                RecognizerIntent.LANGUAGE_MODEL_FREE_FORM,
            )
            putExtra(RecognizerIntent.EXTRA_LANGUAGE, "pt-BR")
            putExtra(RecognizerIntent.EXTRA_PARTIAL_RESULTS, true)
            putExtra(RecognizerIntent.EXTRA_MAX_RESULTS, 3)
        }

        recognizer.setRecognitionListener(object : RecognitionListener {
            override fun onReadyForSpeech(params: Bundle?) {
                onEvent("onReadyForSpeech", null)
            }

            override fun onBeginningOfSpeech() {
                onEvent("onBeginningOfSpeech", null)
            }

            override fun onRmsChanged(rmsdB: Float) {
                onEvent("onRmsChanged", rmsdB.toDouble())
            }

            override fun onBufferReceived(buffer: ByteArray?) {}

            override fun onEndOfSpeech() {
                onEvent("onEndOfSpeech", null)
            }

            override fun onError(error: Int) {
                onEvent("onError", errorName(error))
                destroyRecognizer()
            }

            override fun onResults(results: Bundle?) {
                val matches = results?.getStringArrayList(SpeechRecognizer.RESULTS_RECOGNITION)
                onEvent("onResults", matches?.toList() ?: emptyList<String>())
                destroyRecognizer()
            }

            override fun onPartialResults(partialResults: Bundle?) {
                val matches = partialResults?.getStringArrayList(
                    SpeechRecognizer.RESULTS_RECOGNITION,
                )
                onEvent("onPartialResults", matches?.firstOrNull())
            }

            override fun onEvent(eventType: Int, params: Bundle?) {}
        })

        recognizer.startListening(intent)
    }

    /**
     * Para o reconhecimento e força o envio dos resultados finais.
     */
    fun stopListening() {
        recognizer?.stopListening()
    }

    /**
     * Cancela o reconhecimento sem enviar resultados.
     */
    fun cancel() {
        recognizer?.cancel()
        destroyRecognizer()
    }

    private fun destroyRecognizer() {
        try {
            recognizer?.destroy()
        } catch (_: Exception) {
            // Ignora erro de teardown em alguns OEMs Android.
        }
        recognizer = null
    }

    private fun errorName(error: Int): String {
        return when (error) {
            SpeechRecognizer.ERROR_AUDIO -> "audio"
            SpeechRecognizer.ERROR_CLIENT -> "client"
            SpeechRecognizer.ERROR_INSUFFICIENT_PERMISSIONS -> "insufficient_permissions"
            SpeechRecognizer.ERROR_NETWORK -> "network"
            SpeechRecognizer.ERROR_NETWORK_TIMEOUT -> "network_timeout"
            SpeechRecognizer.ERROR_NO_MATCH -> "no_match"
            SpeechRecognizer.ERROR_RECOGNIZER_BUSY -> "recognizer_busy"
            SpeechRecognizer.ERROR_SERVER -> "server"
            SpeechRecognizer.ERROR_SPEECH_TIMEOUT -> "speech_timeout"
            else -> "unknown"
        }
    }
}
