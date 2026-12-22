package app.inlitx.tiqo

import android.app.Activity
import android.content.Intent
import android.os.Build
import android.os.Bundle
import android.speech.RecognitionListener
import android.speech.RecognizerIntent
import android.speech.SpeechRecognizer
import android.speech.tts.TextToSpeech
import android.speech.tts.UtteranceProgressListener
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import java.util.Locale

/** Oído y voz del sistema para Tiqo. Todo pasa por el hilo principal, como piden SpeechRecognizer y el canal. */
class TiqoVoice(private val activity: Activity, messenger: BinaryMessenger) : MethodChannel.MethodCallHandler {
    private val channel = MethodChannel(messenger, "tiqo/voice")
    private var tts: TextToSpeech? = null
    private var ttsReady = false
    private val waitingForTts = mutableListOf<(Boolean) -> Unit>()
    private var ears: SpeechRecognizer? = null
    private var closed = false

    init {
        channel.setMethodCallHandler(this)
    }

    override fun onMethodCall(call: MethodCall, result: MethodChannel.Result) {
        when (call.method) {
            "can" -> withTts { ok -> result.success(mapOf("speak" to ok, "hear" to hearing())) }
            "speak" -> {
                val text = call.argument<String>("text") ?: ""
                val lang = call.argument<String>("lang") ?: "en"
                withTts { ok ->
                    if (ok) speak(text, lang) else send("spoken", null)
                    result.success(ok)
                }
            }
            "hush" -> {
                tts?.stop()
                result.success(null)
            }
            "listen" -> try {
                listen(call.argument<String>("lang") ?: "en", call.argument<Boolean>("device") == true)
                result.success(null)
            } catch (e: Exception) {
                closeEars()
                result.error("listen", e.message, null)
            }
            "finish" -> {
                ears?.stopListening()
                result.success(null)
            }
            "drop" -> {
                closeEars()
                result.success(null)
            }
            else -> result.notImplemented()
        }
    }

    private fun send(method: String, value: Any?) {
        activity.runOnUiThread { if (!closed) channel.invokeMethod(method, value) }
    }

    private fun hearing(): String = when {
        Build.VERSION.SDK_INT >= Build.VERSION_CODES.S && SpeechRecognizer.isOnDeviceRecognitionAvailable(activity) -> "device"
        SpeechRecognizer.isRecognitionAvailable(activity) -> "service"
        else -> "none"
    }

    private fun withTts(then: (Boolean) -> Unit) {
        if (tts != null && ttsReady) return then(true)
        waitingForTts.add(then)
        if (tts != null) return
        tts = TextToSpeech(activity.applicationContext) { status ->
            // Puede avisar antes de que el constructor devuelva el objeto: se deja para la vuelta siguiente.
            activity.window.decorView.post {
                ttsReady = status == TextToSpeech.SUCCESS && tts != null
                if (ttsReady) {
                    tts?.setOnUtteranceProgressListener(object : UtteranceProgressListener() {
                        override fun onStart(id: String?) {}
                        override fun onDone(id: String?) = send("spoken", null)

                        @Deprecated("Deprecated in Java")
                        override fun onError(id: String?) = send("spoken", null)
                        override fun onError(id: String?, code: Int) = send("spoken", null)
                    })
                } else {
                    tts?.shutdown()
                    tts = null
                }
                val all = waitingForTts.toList()
                waitingForTts.clear()
                all.forEach { it(ttsReady) }
            }
        }
    }

    private fun speak(text: String, lang: String) {
        val t = tts ?: return
        t.language = locale(lang)
        // Entre las voces del idioma, una que no necesite internet.
        try {
            if (t.voice?.isNetworkConnectionRequired == true) {
                t.voices?.firstOrNull { it.locale.language == lang && !it.isNetworkConnectionRequired }?.let { t.voice = it }
            }
        } catch (_: Exception) {
        }
        val limit = TextToSpeech.getMaxSpeechInputLength()
        if (t.speak(text.take(limit), TextToSpeech.QUEUE_FLUSH, null, "tiqo") != TextToSpeech.SUCCESS) send("spoken", null)
    }

    private fun locale(lang: String): Locale {
        val mine = Locale.getDefault()
        return if (mine.language == lang) mine else Locale(lang, if (lang == "es") "ES" else "US")
    }

    private fun listen(lang: String, device: Boolean) {
        closeEars()
        val r = if (device && Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) SpeechRecognizer.createOnDeviceSpeechRecognizer(activity)
        else SpeechRecognizer.createSpeechRecognizer(activity)
        ears = r
        r.setRecognitionListener(object : RecognitionListener {
            override fun onReadyForSpeech(params: Bundle?) {}
            override fun onBeginningOfSpeech() {}
            override fun onRmsChanged(db: Float) {
                if (ears === r) send("level", db.toDouble())
            }

            override fun onBufferReceived(buffer: ByteArray?) {}
            override fun onEndOfSpeech() {}
            override fun onPartialResults(partial: Bundle?) {
                val text = first(partial)
                if (ears === r && text.isNotEmpty()) send("partial", text)
            }

            override fun onResults(results: Bundle?) {
                if (ears !== r) return
                closeEars()
                send("heard", first(results))
            }

            override fun onError(error: Int) {
                if (ears !== r) return
                closeEars()
                send("deaf", when (error) {
                    SpeechRecognizer.ERROR_NO_MATCH, SpeechRecognizer.ERROR_SPEECH_TIMEOUT -> "silence"
                    SpeechRecognizer.ERROR_INSUFFICIENT_PERMISSIONS -> "permission"
                    else -> "error"
                })
            }

            override fun onEvent(type: Int, params: Bundle?) {}
        })
        r.startListening(Intent(RecognizerIntent.ACTION_RECOGNIZE_SPEECH).apply {
            putExtra(RecognizerIntent.EXTRA_LANGUAGE_MODEL, RecognizerIntent.LANGUAGE_MODEL_FREE_FORM)
            putExtra(RecognizerIntent.EXTRA_LANGUAGE, locale(lang).toLanguageTag())
            putExtra(RecognizerIntent.EXTRA_PARTIAL_RESULTS, true)
            putExtra(RecognizerIntent.EXTRA_MAX_RESULTS, 1)
            if (device) putExtra(RecognizerIntent.EXTRA_PREFER_OFFLINE, true)
        })
    }

    private fun first(b: Bundle?): String = b?.getStringArrayList(SpeechRecognizer.RESULTS_RECOGNITION)?.firstOrNull() ?: ""

    private fun closeEars() {
        val r = ears ?: return
        ears = null
        r.cancel()
        r.destroy()
    }

    /** Al salir de la app se calla y deja de escuchar, avisando a quien esperaba. */
    fun quiet() {
        tts?.stop()
        send("spoken", null)
        if (ears == null) return
        closeEars()
        send("deaf", "silence")
    }

    fun close() {
        closed = true
        channel.setMethodCallHandler(null)
        closeEars()
        tts?.stop()
        tts?.shutdown()
        tts = null
        ttsReady = false
    }
}
