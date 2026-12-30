package com.resumebuilder.app.ui.ats

import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.ExperimentalLayoutApi
import androidx.compose.foundation.layout.FlowRow
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.CircularProgressIndicator
import androidx.compose.material3.ExperimentalMaterial3Api
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Scaffold
import androidx.compose.material3.Surface
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.platform.LocalClipboardManager
import androidx.compose.ui.unit.dp
import androidx.compose.ui.window.Dialog
import androidx.compose.ui.window.DialogProperties
import com.resumebuilder.app.ats.ATSAnalyzer
import com.resumebuilder.app.ats.ATSReport
import com.resumebuilder.app.data.Resume
import com.resumebuilder.app.render.ResumeDocument
import com.resumebuilder.app.ui.components.CardSection
import com.resumebuilder.app.ui.components.Field
import com.resumebuilder.app.ui.components.PrimaryButton
import com.resumebuilder.app.ui.components.ScreenBar
import com.resumebuilder.app.ui.components.SoftButton

/** Checks a resume against a pasted job description. Runs on the device; the job text is never uploaded or saved. */
@OptIn(ExperimentalMaterial3Api::class)
@Composable
fun AtsCheckScreen(resume: Resume, initialJob: String = "", onClose: () -> Unit) {
    var job by remember { mutableStateOf(initialJob) }
    var report by remember { mutableStateOf<ATSReport?>(null) }
    val clipboard = LocalClipboardManager.current

    Dialog(onDismissRequest = onClose, properties = DialogProperties(usePlatformDefaultWidth = false, decorFitsSystemWindows = false)) {
        Surface(Modifier.fillMaxSize()) {
            Scaffold(containerColor = MaterialTheme.colorScheme.background, topBar = { ScreenBar("ATS check", onClose) }) { padding ->
                Column(Modifier.padding(padding).verticalScroll(rememberScrollState()).padding(16.dp), verticalArrangement = Arrangement.spacedBy(16.dp)) {
                    CardSection("Job posting") {
                        Field(job, { job = it; report = null }, "Paste the job posting here.", singleLine = false, minLines = 6)
                        Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                            SoftButton("Paste", { clipboard.getText()?.text?.let { job = it; report = null } })
                            PrimaryButton("Analyze", { report = ATSAnalyzer.analyze(job, ResumeDocument(resume)) }, Modifier.weight(1f), enabled = job.isNotBlank())
                        }
                        Text("Runs on your device. The job text is never uploaded or saved.", style = MaterialTheme.typography.bodySmall, color = MaterialTheme.colorScheme.onSurfaceVariant)
                    }
                    report?.let { Report(it) }
                    if (report == null) {
                        // Structure checks don't need a job posting.
                        val checks = remember(resume) { ATSAnalyzer.structureChecks(ResumeDocument(resume)) }
                        Checks(checks)
                    }
                }
            }
        }
    }
}

@Composable
private fun Report(r: ATSReport) {
    val color = when { r.score >= 70 -> Color(0xFF34C759); r.score >= 40 -> Color(0xFFFF9500); else -> Color(0xFFFF3B30) }
    CardSection("Keyword match") {
        Row(Modifier.fillMaxWidth(), verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(16.dp)) {
            Box(contentAlignment = Alignment.Center) {
                CircularProgressIndicator(progress = { r.score / 100f }, Modifier.size(84.dp), color = color, strokeWidth = 8.dp, trackColor = MaterialTheme.colorScheme.surfaceVariant)
                Text("${r.score}", style = MaterialTheme.typography.headlineMedium)
            }
            Text(when { r.score >= 70 -> "Strong match"; r.score >= 40 -> "Partial match"; else -> "Weak match" } +
                ". Add the missing words below where they are true for you.", Modifier.weight(1f))
        }
    }
    if (r.matched.isNotEmpty()) CardSection("In your resume") { Chips(r.matched, MaterialTheme.colorScheme.primary) }
    if (r.missing.isNotEmpty()) CardSection("Not found") { Chips(r.missing, MaterialTheme.colorScheme.error) }
    Checks(r.checks)
    Text("This is a guide, not a real ATS. Systems differ, and a high score isn't a hiring chance.", style = MaterialTheme.typography.bodySmall, color = MaterialTheme.colorScheme.onSurfaceVariant)
}

@OptIn(ExperimentalLayoutApi::class)
@Composable
private fun Chips(words: List<String>, color: Color) {
    FlowRow(horizontalArrangement = Arrangement.spacedBy(6.dp), verticalArrangement = Arrangement.spacedBy(6.dp)) {
        words.forEach { w ->
            Text(w, Modifier.clip(RoundedCornerShape(50)).background(color.copy(alpha = 0.12f)).padding(horizontal = 10.dp, vertical = 4.dp),
                color = color, style = MaterialTheme.typography.labelLarge)
        }
    }
}

@Composable
private fun Checks(checks: List<ATSReport.Check>) {
    CardSection("Structure") {
        checks.forEach { c ->
            val color = when (c.status) { ATSReport.Status.Pass -> Color(0xFF34C759); ATSReport.Status.Warn -> Color(0xFFFF9500); ATSReport.Status.Fail -> Color(0xFFFF3B30) }
            Row(verticalAlignment = Alignment.Top, horizontalArrangement = Arrangement.spacedBy(10.dp)) {
                Box(Modifier.padding(top = 6.dp).size(10.dp).clip(CircleShape).background(color))
                Column { Text(c.title, style = MaterialTheme.typography.titleSmall); Text(c.detail, style = MaterialTheme.typography.bodySmall, color = MaterialTheme.colorScheme.onSurfaceVariant) }
            }
        }
    }
}

