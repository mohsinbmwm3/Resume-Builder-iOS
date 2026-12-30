package com.resumebuilder.app.ui.resumes

import androidx.compose.foundation.layout.navigationBarsPadding
import androidx.compose.foundation.BorderStroke
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.verticalScroll
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.automirrored.filled.KeyboardArrowRight
import androidx.compose.material.icons.filled.DocumentScanner
import androidx.compose.material.icons.outlined.Description
import androidx.compose.material.icons.outlined.Article
import androidx.compose.material3.Icon
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Scaffold
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.unit.dp
import androidx.compose.ui.window.Dialog
import androidx.compose.ui.window.DialogProperties
import com.resumebuilder.app.data.Resume
import com.resumebuilder.app.render.ResumeDocument
import com.resumebuilder.app.render.ResumeStyle
import com.resumebuilder.app.render.ResumeTemplate
import com.resumebuilder.app.starters.ResumeStarter
import com.resumebuilder.app.starters.SampleResume
import com.resumebuilder.app.starters.StarterLibrary
import com.resumebuilder.app.ui.components.PrimaryButton
import com.resumebuilder.app.ui.components.ScreenBar

/** Supplied by the scan feature. Shows its own screen and returns a resume. */
val LocalScanScreen = androidx.compose.runtime.staticCompositionLocalOf<(@Composable (onResume: (Resume) -> Unit, onClose: () -> Unit) -> Unit)?> { null }

/** Pick a starting point and a template, then create. [onCreate] gets a null starter for a blank resume. */
@Composable
fun NewResumeSheet(onDismiss: () -> Unit, onCreate: (ResumeStarter?, ResumeTemplate) -> Unit, onImport: (Resume) -> Unit) {
    var useSample by remember { mutableStateOf(false) }
    var starterId by remember { mutableStateOf(StarterLibrary.defaultId) }
    var template by remember { mutableStateOf(ResumeTemplate.Classic) }
    var preview by remember { mutableStateOf(SampleResume.make()) }
    var showScan by remember { mutableStateOf(false) }
    val scan = LocalScanScreen.current

    fun select(s: ResumeStarter) { starterId = s.id; template = s.template; preview = s.build() }

    Dialog(onDismissRequest = onDismiss, properties = DialogProperties(usePlatformDefaultWidth = false, decorFitsSystemWindows = false)) {
        androidx.compose.material3.Surface(Modifier.fillMaxSize()) {
            if (showScan && scan != null) {
                scan({ r -> showScan = false; onImport(r) }, { showScan = false })
            } else Scaffold(
                containerColor = MaterialTheme.colorScheme.background,
                topBar = { ScreenBar("New resume", onDismiss) },
                bottomBar = {
                    androidx.compose.material3.Surface(tonalElevation = 3.dp, modifier = androidx.compose.ui.Modifier.navigationBarsPadding()) {
                        PrimaryButton("Create resume", { onCreate(if (useSample) StarterLibrary.starter(starterId) else null, template) },
                            Modifier.padding(16.dp))
                    }
                }
            ) { padding ->
                Column(Modifier.padding(padding).verticalScroll(rememberScrollState()).padding(16.dp), verticalArrangement = Arrangement.spacedBy(28.dp)) {
                    Column(verticalArrangement = Arrangement.spacedBy(12.dp)) {
                        Text("Start from", style = MaterialTheme.typography.titleMedium)
                        Row(horizontalArrangement = Arrangement.spacedBy(12.dp)) {
                            OptionCard("Blank", "Start fresh", Icons.Outlined.Description, !useSample, Modifier.weight(1f)) {
                                useSample = false; preview = SampleResume.make()
                            }
                            OptionCard("Sample", "Pick your kind of job", Icons.Outlined.Article, useSample, Modifier.weight(1f)) {
                                useSample = true; StarterLibrary.starter(starterId)?.let(::select)
                            }
                        }
                        if (scan != null) {
                            Row(Modifier.fillMaxWidth().clip(MaterialTheme.shapes.medium).background(MaterialTheme.colorScheme.surface)
                                .clickable { showScan = true }.padding(16.dp), verticalAlignment = androidx.compose.ui.Alignment.CenterVertically,
                                horizontalArrangement = Arrangement.spacedBy(12.dp)) {
                                Icon(Icons.Default.DocumentScanner, null, tint = MaterialTheme.colorScheme.primary)
                                Column(Modifier.weight(1f)) {
                                    Text("Scan a printed resume", style = MaterialTheme.typography.titleSmall)
                                    Text("Turn paper or screenshots into an editable resume", style = MaterialTheme.typography.bodySmall,
                                        color = MaterialTheme.colorScheme.onSurfaceVariant)
                                }
                                Icon(Icons.AutoMirrored.Filled.KeyboardArrowRight, null)
                            }
                        }
                    }

                    if (useSample) {
                        Column(verticalArrangement = Arrangement.spacedBy(14.dp)) {
                            Text("Sample for", style = MaterialTheme.typography.titleMedium)
                            Text("Every sample is fictional. Replace it with your own details.", style = MaterialTheme.typography.bodySmall,
                                color = MaterialTheme.colorScheme.onSurfaceVariant)
                            StarterLibrary.categories.forEach { category ->
                                Text(category, style = MaterialTheme.typography.labelLarge, color = MaterialTheme.colorScheme.onSurfaceVariant)
                                StarterLibrary.all.filter { it.category == category }.chunked(2).forEach { pair ->
                                    Row(horizontalArrangement = Arrangement.spacedBy(10.dp)) {
                                        pair.forEach { s -> StarterCard(s, s.id == starterId, Modifier.weight(1f)) { select(s) } }
                                        if (pair.size == 1) androidx.compose.foundation.layout.Spacer(Modifier.weight(1f))
                                    }
                                }
                            }
                        }
                    }

                    Column(verticalArrangement = Arrangement.spacedBy(12.dp)) {
                        Text("Template", style = MaterialTheme.typography.titleMedium)
                        val doc = remember(preview) { ResumeDocument(preview) }
                        val base = remember(preview) { ResumeStyle.from(preview.theme) }
                        TemplateRow("Color", ResumeTemplate.colorTemplates, doc, base, template) { template = it }
                        TemplateRow("Black and white", ResumeTemplate.simpleTemplates, doc, base, template) { template = it }
                    }
                }
            }
        }
    }
}

@Composable
private fun OptionCard(title: String, subtitle: String, icon: androidx.compose.ui.graphics.vector.ImageVector, selected: Boolean, modifier: Modifier, onClick: () -> Unit) {
    Column(
        modifier.clip(MaterialTheme.shapes.medium).background(MaterialTheme.colorScheme.surface)
            .border(BorderStroke(2.dp, if (selected) MaterialTheme.colorScheme.primary else androidx.compose.ui.graphics.Color.Transparent), MaterialTheme.shapes.medium)
            .clickable(onClick = onClick).padding(16.dp),
        verticalArrangement = Arrangement.spacedBy(8.dp)
    ) {
        Icon(icon, null, tint = MaterialTheme.colorScheme.primary)
        Text(title, style = MaterialTheme.typography.titleSmall)
        Text(subtitle, style = MaterialTheme.typography.bodySmall, color = MaterialTheme.colorScheme.onSurfaceVariant)
    }
}

@Composable
private fun StarterCard(s: ResumeStarter, selected: Boolean, modifier: Modifier, onClick: () -> Unit) {
    Column(
        modifier.clip(MaterialTheme.shapes.medium).background(MaterialTheme.colorScheme.surfaceVariant)
            .border(BorderStroke(2.dp, if (selected) MaterialTheme.colorScheme.primary else androidx.compose.ui.graphics.Color.Transparent), MaterialTheme.shapes.medium)
            .clickable(onClick = onClick).padding(12.dp),
        verticalArrangement = Arrangement.spacedBy(2.dp)
    ) {
        Text(s.profession, style = MaterialTheme.typography.titleSmall, maxLines = 2)
        Text(s.blurb, style = MaterialTheme.typography.bodySmall, color = MaterialTheme.colorScheme.onSurfaceVariant, maxLines = 1)
    }
}
