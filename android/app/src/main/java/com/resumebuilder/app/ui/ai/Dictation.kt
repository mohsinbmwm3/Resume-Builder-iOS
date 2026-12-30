package com.resumebuilder.app.ui.ai

import android.Manifest
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.os.Bundle
import android.speech.RecognitionListener
import android.speech.RecognizerIntent
import android.speech.SpeechRecognizer
import androidx.activity.compose.rememberLauncherForActivityResult
import androidx.activity.result.contract.ActivityResultContracts
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.padding
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.Mic
import androidx.compose.material3.AlertDialog
import androidx.compose.material3.CircularProgressIndicator
import androidx.compose.material3.Icon
import androidx.compose.material3.IconButton
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.OutlinedButton
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.runtime.Composable
import androidx.compose.runtime.DisposableEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.setValue
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.unit.dp
import androidx.core.content.ContextCompat
import com.resumebuilder.app.AppContainer
import com.resumebuilder.app.ai.AiInput
import com.resumebuilder.app.ai.AiTask
import com.resumebuilder.app.ai.SpeechCleanup
import com.resumebuilder.app.ai.SpeechTarget
import kotlinx.coroutines.launch

/** Wraps Android's speech recognizer. Partial results arrive as the person talks. */
class Dictation(private val context: Context) {
    var listening by mutableStateOf(false); private set
    var transcript by mutableStateOf(""); private set
    var error by mutableStateOf<String?>(null); private set
    private var recognizer: SpeechRecognizer? = null
    private var onFinal: ((String) -> Unit)? = null

    val isAvailable get() = SpeechRecognizer.isRecognitionAvailable(context)

    fun start(onFinal: (String) -> Unit) {
        if (!isAvailable) { error = "Speech recognition isn't available on this device."; return }
        stop(cancel = true)
        this.onFinal = onFinal
        transcript = ""; error = null
        val r = SpeechRecognizer.createSpeechRecognizer(context)
        recognizer = r
        r.setRecognitionListener(object : RecognitionListener {
            override fun onReadyForSpeech(params: Bundle?) { listening = true }
            override fun onBeginningOfSpeech() {}
            override fun onRmsChanged(rmsdB: Float) {}
            override fun onBufferReceived(buffer: ByteArray?) {}
            override fun onEndOfSpeech() {}
            override fun onEvent(eventType: Int, params: Bundle?) {}
            override fun onPartialResults(partialResults: Bundle?) {
                partialResults?.getStringArrayList(SpeechRecognizer.RESULTS_RECOGNITION)?.firstOrNull()?.let { transcript = it }
            }
            override fun onResults(results: Bundle?) {
                val text = results?.getStringArrayList(SpeechRecognizer.RESULTS_RECOGNITION)?.firstOrNull() ?: transcript
                listening = false
                transcript = text
                release()
                this@Dictation.onFinal?.invoke(text)
            }
            override fun onError(code: Int) {
                listening = false
                val keep = transcript
                release()
                if (code == SpeechRecognizer.ERROR_NO_MATCH || code == SpeechRecognizer.ERROR_SPEECH_TIMEOUT) {
                    if (keep.isNotBlank()) onFinal?.invoke(keep) else error = "I didn't catch that. Try again."
                } else error = "Speech recognition stopped (error $code)."
            }
        })
        r.startListening(Intent(RecognizerIntent.ACTION_RECOGNIZE_SPEECH).apply {
            putExtra(RecognizerIntent.EXTRA_LANGUAGE_MODEL, RecognizerIntent.LANGUAGE_MODEL_FREE_FORM)
            putExtra(RecognizerIntent.EXTRA_PARTIAL_RESULTS, true)
        })
    }

    /** Ends the recording and delivers what was heard. */
    fun stop(cancel: Boolean = false) {
        val r = recognizer ?: return
        if (cancel) { r.cancel(); release(); listening = false } else r.stopListening()
    }

    private fun release() { recognizer?.destroy(); recognizer = null }
    fun destroy() { onFinal = null; release(); listening = false }
}

/**
 * A microphone button. The speech is cleaned up (and, for bullets, rewritten by AI when it is set up)
 * and handed to [onLines]. Nothing is added that wasn't said.
 */
@Composable
fun VoiceButton(container: AppContainer, target: SpeechTarget, context: () -> String = { "" }, label: String? = null, onLines: (List<String>) -> Unit) {
    val ctx = LocalContext.current
    val dictation = remember { Dictation(ctx) }
    val scope = rememberCoroutineScope()
    var working by remember { mutableStateOf(false) }
    var show by remember { mutableStateOf(false) }
    var message by remember { mutableStateOf<String?>(null) }
    DisposableEffect(Unit) { onDispose { dictation.destroy() } }

    fun begin() {
        show = true
        dictation.start { heard ->
            show = false
            if (heard.isBlank()) return@start
            scope.launch {
                working = true
                var lines = SpeechCleanup.clean(heard, target)
                if (target == SpeechTarget.Bullets && container.ai.isConfigured) {
                    lines = runCatching {
                        container.ai.run(AiTask.BulletsFromSpeech, AiInput(text = heard, context = context())).lines
                    }.getOrNull()?.takeIf { it.isNotEmpty() } ?: lines
                }
                working = false
                if (lines.isNotEmpty()) onLines(lines) else message = "I didn't catch that. Try again."
            }
        }
    }

    val permission = rememberLauncherForActivityResult(ActivityResultContracts.RequestPermission()) { granted ->
        if (granted) begin() else message = "Turn on microphone access for Resume Builder in Settings to dictate."
    }
    val click = {
        if (ContextCompat.checkSelfPermission(ctx, Manifest.permission.RECORD_AUDIO) == PackageManager.PERMISSION_GRANTED) begin()
        else permission.launch(Manifest.permission.RECORD_AUDIO)
    }

    if (working) CircularProgressIndicator(Modifier.padding(8.dp), strokeWidth = 2.dp)
    else if (label != null) OutlinedButton(click) { Icon(Icons.Default.Mic, null); Text("  $label") }
    else IconButton(click) { Icon(Icons.Default.Mic, "Speak") }

    if (show) {
        AlertDialog(
            onDismissRequest = { dictation.stop(cancel = true); show = false },
            title = { Text(if (dictation.listening) "Listening…" else "Getting ready…") },
            text = {
                Column {
                    Text(dictation.transcript.ifEmpty { "Describe it in your own words." }, color = MaterialTheme.colorScheme.onSurfaceVariant)
                    dictation.error?.let { Text(it, color = MaterialTheme.colorScheme.error, modifier = Modifier.padding(top = 8.dp)) }
                }
            },
            confirmButton = { TextButton({ if (dictation.error != null) show = false else dictation.stop() }) { Text(if (dictation.error != null) "Close" else "Done") } },
            dismissButton = { TextButton({ dictation.stop(cancel = true); show = false }) { Text("Cancel") } }
        )
    }
    message?.let { m ->
        AlertDialog(onDismissRequest = { message = null }, title = { Text("Voice input") }, text = { Text(m) },
            confirmButton = { TextButton({ message = null }) { Text("OK") } })
    }
}

