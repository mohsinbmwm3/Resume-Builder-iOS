package com.resumebuilder.app.ui.scan

import android.app.Activity
import android.net.Uri
import androidx.activity.compose.rememberLauncherForActivityResult
import androidx.activity.result.IntentSenderRequest
import androidx.activity.result.PickVisualMediaRequest
import androidx.activity.result.contract.ActivityResultContracts
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.verticalScroll
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.DocumentScanner
import androidx.compose.material.icons.filled.PhotoLibrary
import androidx.compose.material3.CircularProgressIndicator
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Scaffold
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.setValue
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.unit.dp
import com.google.mlkit.vision.documentscanner.GmsDocumentScannerOptions
import com.google.mlkit.vision.documentscanner.GmsDocumentScanning
import com.google.mlkit.vision.documentscanner.GmsDocumentScanningResult
import com.resumebuilder.app.data.Resume
import com.resumebuilder.app.scan.ParsedResume
import com.resumebuilder.app.scan.ResumeScanner
import com.resumebuilder.app.scan.ResumeTextParser
import com.resumebuilder.app.scan.ScanException
import com.resumebuilder.app.scan.ScanLayout
import com.resumebuilder.app.ui.components.CardSection
import com.resumebuilder.app.ui.components.PrimaryButton
import com.resumebuilder.app.ui.components.ScreenBar
import com.resumebuilder.app.ui.components.SoftButton
import kotlinx.coroutines.launch

private sealed class ScanPhase {
    data object Idle : ScanPhase()
    data object Working : ScanPhase()
    data class Failed(val message: String) : ScanPhase()
    data class Done(val parsed: ParsedResume, val layout: ScanLayout) : ScanPhase()
}

/** Turn a printed resume into an editable one. The text is read on the device and nothing is uploaded. */
@Composable
fun ScanScreen(onResume: (Resume) -> Unit, onClose: () -> Unit) {
    val context = LocalContext.current
    val scope = rememberCoroutineScope()
    var phase by remember { mutableStateOf<ScanPhase>(ScanPhase.Idle) }

    fun process(uris: List<Uri>) {
        if (uris.isEmpty()) return
        phase = ScanPhase.Working
        scope.launch {
            phase = try {
                val (lines, images) = ResumeScanner.recognize(context, uris)
                val layout = ResumeScanner.analyzeLayout(lines, images)
                val parsed = ResumeTextParser.parse(ResumeScanner.readingOrder(lines, layout))
                if (parsed.isEmpty) ScanPhase.Failed("I couldn't find a resume in that. Try a flatter, brighter photo.") else ScanPhase.Done(parsed, layout)
            } catch (e: ScanException) { ScanPhase.Failed(e.message ?: "I couldn't read that.") }
            catch (e: Exception) { ScanPhase.Failed("Something went wrong while reading the page. Try again.") }
        }
    }

    val scanner = rememberLauncherForActivityResult(ActivityResultContracts.StartIntentSenderForResult()) { result ->
        if (result.resultCode == Activity.RESULT_OK) {
            GmsDocumentScanningResult.fromActivityResultIntent(result.data)?.pages?.map { it.imageUri }?.let(::process)
        }
    }
    val picker = rememberLauncherForActivityResult(ActivityResultContracts.PickMultipleVisualMedia(8)) { uris -> process(uris) }

    Scaffold(containerColor = MaterialTheme.colorScheme.background, topBar = { ScreenBar("Scan a resume", onClose) }) { padding ->
        Column(Modifier.padding(padding).verticalScroll(rememberScrollState()).padding(16.dp), verticalArrangement = Arrangement.spacedBy(16.dp)) {
            when (val p = phase) {
                ScanPhase.Idle, is ScanPhase.Failed -> {
                    CardSection("Scan a printed resume") {
                        Text("Photograph a printed resume or choose pictures of one. The text is read on your device, then rebuilt as an editable resume that matches the closest template. Nothing is uploaded.",
                            style = MaterialTheme.typography.bodyMedium, color = MaterialTheme.colorScheme.onSurfaceVariant)
                        PrimaryButton("Scan with camera", {
                            val options = GmsDocumentScannerOptions.Builder()
                                .setGalleryImportAllowed(false).setPageLimit(5)
                                .setResultFormats(GmsDocumentScannerOptions.RESULT_FORMAT_JPEG)
                                .setScannerMode(GmsDocumentScannerOptions.SCANNER_MODE_BASE).build()
                            GmsDocumentScanning.getClient(options).getStartScanIntent(context as Activity)
                                .addOnSuccessListener { scanner.launch(IntentSenderRequest.Builder(it).build()) }
                                .addOnFailureListener { phase = ScanPhase.Failed("The camera scanner isn't available here. Choose photos instead.") }
                        }, icon = Icons.Default.DocumentScanner)
                        SoftButton("Choose photos or screenshots", { picker.launch(PickVisualMediaRequest(ActivityResultContracts.PickVisualMedia.ImageOnly)) },
                            Modifier.fillMaxWidth(), icon = Icons.Default.PhotoLibrary)
                        Text("Use bright, even light and lay the page flat. For several pages, scan or pick them in order. Always check the result, because scanned text can have small mistakes.",
                            style = MaterialTheme.typography.bodySmall, color = MaterialTheme.colorScheme.onSurfaceVariant)
                    }
                    if (p is ScanPhase.Failed) Text(p.message, color = MaterialTheme.colorScheme.error)
                }
                ScanPhase.Working -> {
                    CircularProgressIndicator()
                    Text("Recognizing text on your device…", color = MaterialTheme.colorScheme.onSurfaceVariant)
                }
                is ScanPhase.Done -> {
                    val parsed = p.parsed
                    CardSection("Found a resume") {
                        Text(parsed.name.ifEmpty { "Name not found" }, style = MaterialTheme.typography.titleMedium)
                        Text("${parsed.sections.size} sections", color = MaterialTheme.colorScheme.onSurfaceVariant)
                        Text("${p.layout.template.displayName}${if (p.layout.isTwoColumn) " · two columns" else ""}${if (p.layout.hasColor) " · color" else " · black and white"}")
                        Text("You can change the template any time in the Design tab.", style = MaterialTheme.typography.bodySmall, color = MaterialTheme.colorScheme.onSurfaceVariant)
                    }
                    PrimaryButton("Create resume", { onResume(parsed.makeResume(p.layout)) })
                    Text("Review everything after it opens. Scanned text can contain small mistakes.", style = MaterialTheme.typography.bodySmall, color = MaterialTheme.colorScheme.onSurfaceVariant)
                }
            }
        }
    }
}
