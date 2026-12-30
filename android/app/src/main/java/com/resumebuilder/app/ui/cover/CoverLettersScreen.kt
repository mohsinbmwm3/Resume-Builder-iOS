package com.resumebuilder.app.ui.cover

import androidx.activity.compose.BackHandler
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.verticalScroll
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.Add
import androidx.compose.material.icons.filled.Refresh
import androidx.compose.material.icons.filled.Share
import androidx.compose.material.icons.outlined.Email
import androidx.compose.material3.AlertDialog
import androidx.compose.material3.CircularProgressIndicator
import androidx.compose.material3.DropdownMenu
import androidx.compose.material3.DropdownMenuItem
import androidx.compose.material3.FilterChip
import androidx.compose.material3.FloatingActionButton
import androidx.compose.material3.Icon
import androidx.compose.material3.IconButton
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.OutlinedButton
import androidx.compose.material3.Scaffold
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.runtime.Composable
import androidx.compose.runtime.collectAsState
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import com.resumebuilder.app.AppContainer
import com.resumebuilder.app.cover.CoverLetterPdf
import com.resumebuilder.app.cover.CoverLetterStyle
import com.resumebuilder.app.cover.CoverLetterText
import com.resumebuilder.app.cover.CoverLetterTone
import com.resumebuilder.app.cover.applying
import com.resumebuilder.app.cover.displayTitle
import com.resumebuilder.app.cover.style
import com.resumebuilder.app.cover.tone
import com.resumebuilder.app.data.CoverLetter
import com.resumebuilder.app.data.JobApplication
import com.resumebuilder.app.data.Resume
import com.resumebuilder.app.data.now
import com.resumebuilder.app.render.PageFormat
import com.resumebuilder.app.ui.components.CardSection
import com.resumebuilder.app.ui.components.EmptyState
import com.resumebuilder.app.ui.components.Field
import com.resumebuilder.app.ui.components.PrimaryButton
import com.resumebuilder.app.ui.components.ScreenBar
import com.resumebuilder.app.ui.components.formatDate
import com.resumebuilder.app.ui.components.rememberDraft
import com.resumebuilder.app.util.ExportFiles
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext
import java.util.UUID

/** Writes the body of a letter. The AI feature replaces the default, which uses a plain template. */
fun interface LetterDrafter {
    suspend fun draft(resume: Resume, company: String, role: String, hiringManager: String, jobDescription: String, tone: CoverLetterTone): String
}

val LocalLetterDrafter = androidx.compose.runtime.staticCompositionLocalOf {
    LetterDrafter { resume, company, role, _, _, tone -> CoverLetterText.fallbackDraft(resume.person.headline, company, role, tone) }
}

@Composable
fun CoverLettersScreen(container: AppContainer, trailing: @Composable () -> Unit = {}) {
    val repo = container.repo
    val letters by repo.coverLetters().collectAsState(initial = emptyList())
    val resumes by repo.resumes().collectAsState(initial = emptyList())
    val scope = rememberCoroutineScope()
    var openId by remember { mutableStateOf<UUID?>(null) }
    var showNew by remember { mutableStateOf(false) }
    var deleting by remember { mutableStateOf<CoverLetter?>(null) }
    BackHandler(openId != null) { openId = null }

    val open = letters.firstOrNull { it.id == openId }
    if (open != null) {
        LetterEditor(container, open, resumes) { openId = null }
        return
    }

    Scaffold(
        containerColor = MaterialTheme.colorScheme.background,
        topBar = { ScreenBar("Cover letters", large = true) { trailing() } },
        floatingActionButton = { FloatingActionButton({ showNew = true }) { Icon(Icons.Default.Add, "New cover letter") } }
    ) { padding ->
        if (letters.isEmpty()) {
            EmptyState(Icons.Outlined.Email, "No cover letters yet", "Write a letter for a job. It takes its look from your resume.", Modifier.padding(padding)) {
                PrimaryButton("New cover letter", { showNew = true }, Modifier.padding(top = 8.dp))
            }
        } else {
            LazyColumn(Modifier.padding(padding).fillMaxSize(), contentPadding = androidx.compose.foundation.layout.PaddingValues(16.dp),
                verticalArrangement = Arrangement.spacedBy(12.dp)) {
                items(letters, key = { it.id.toString() }) { l ->
                    Row(Modifier.fillMaxWidth().clickable { openId = l.id }.padding(vertical = 4.dp), verticalAlignment = Alignment.CenterVertically) {
                        Column(Modifier.weight(1f)) {
                            Text(l.displayTitle, style = MaterialTheme.typography.titleSmall, maxLines = 1, overflow = TextOverflow.Ellipsis)
                            Text("${l.style.title} · edited ${formatDate(l.updatedAt)}", style = MaterialTheme.typography.bodySmall,
                                color = MaterialTheme.colorScheme.onSurfaceVariant)
                        }
                        TextButton({ deleting = l }) { Text("Delete") }
                    }
                }
            }
        }
    }

    if (showNew) NewLetterSheet(container, resumes, onDismiss = { showNew = false }) { id -> showNew = false; openId = id }
    deleting?.let { l ->
        AlertDialog(
            onDismissRequest = { deleting = null },
            title = { Text("Delete this cover letter?") },
            text = { Text("\"${l.displayTitle}\" will be permanently removed.") },
            confirmButton = { TextButton({ deleting = null; scope.launch { repo.deleteCoverLetter(l.id) } }) { Text("Delete") } },
            dismissButton = { TextButton({ deleting = null }) { Text("Cancel") } }
        )
    }
}

@Composable
private fun NewLetterSheet(container: AppContainer, resumes: List<Resume>, onDismiss: () -> Unit, onCreated: (UUID) -> Unit) {
    val repo = container.repo
    val applications by repo.applications().collectAsState(initial = emptyList())
    val drafter = LocalLetterDrafter.current
    val scope = rememberCoroutineScope()
    var resumeId by remember { mutableStateOf(resumes.firstOrNull()?.id) }
    var company by remember { mutableStateOf("") }
    var role by remember { mutableStateOf("") }
    var manager by remember { mutableStateOf("") }
    var jd by remember { mutableStateOf("") }
    var tone by remember { mutableStateOf(CoverLetterTone.Professional) }
    var working by remember { mutableStateOf(false) }
    var resumeMenu by remember { mutableStateOf(false) }
    var appMenu by remember { mutableStateOf(false) }
    val resume = resumes.firstOrNull { it.id == resumeId }

    androidx.compose.ui.window.Dialog(onDismissRequest = onDismiss, properties = androidx.compose.ui.window.DialogProperties(usePlatformDefaultWidth = false)) {
        androidx.compose.material3.Surface(Modifier.fillMaxSize()) {
            Scaffold(containerColor = MaterialTheme.colorScheme.background, topBar = { ScreenBar("New cover letter", onDismiss) },
                bottomBar = {
                    if (resume != null) androidx.compose.material3.Surface(tonalElevation = 3.dp) {
                        Box(Modifier.padding(16.dp)) {
                            PrimaryButton(if (working) "Writing…" else "Create letter", {
                                working = true
                                scope.launch {
                                    val body = runCatching { drafter.draft(resume, company, role, manager, jd, tone) }
                                        .getOrElse { CoverLetterText.fallbackDraft(resume.person.headline, company, role, tone) }
                                    val letter = CoverLetter(companyName = company.trim(), role = role.trim(), hiringManager = manager.trim(),
                                        jobDescription = jd, body = CoverLetterText.tidy(body), toneRaw = tone.raw).applying(resume)
                                    repo.save(letter)
                                    working = false
                                    onCreated(letter.id)
                                }
                            }, enabled = !working)
                        }
                    }
                }) { padding ->
                Column(Modifier.padding(padding).verticalScroll(rememberScrollState()).padding(16.dp), verticalArrangement = Arrangement.spacedBy(16.dp)) {
                    if (resumes.isEmpty()) {
                        CardSection("Create a resume first") {
                            Text("A cover letter uses your resume for your details, style and color. Make a resume, then come back.")
                        }
                    } else {
                        CardSection("Based on") {
                            Box {
                                OutlinedButton({ resumeMenu = true }, Modifier.fillMaxWidth()) { Text(resume?.title ?: "Choose a resume") }
                                DropdownMenu(resumeMenu, { resumeMenu = false }) {
                                    resumes.forEach { r -> DropdownMenuItem({ Text(r.title) }, { resumeId = r.id; resumeMenu = false }) }
                                }
                            }
                            Text("Your details, template style and color come from this resume. Edit the resume to change them.",
                                style = MaterialTheme.typography.bodySmall, color = MaterialTheme.colorScheme.onSurfaceVariant)
                        }
                        CardSection("The job") {
                            if (applications.isNotEmpty()) Box {
                                OutlinedButton({ appMenu = true }) { Text("Fill from a tracked application") }
                                DropdownMenu(appMenu, { appMenu = false }) {
                                    applications.forEach { a ->
                                        DropdownMenuItem({ Text("${a.role.ifEmpty { "Role" }}, ${a.company}") }, {
                                            appMenu = false; company = a.company; role = a.role; jd = a.jobDescription
                                        })
                                    }
                                }
                            }
                            Field(company, { company = it }, "Company")
                            Field(role, { role = it }, "Role")
                            val headline = resume?.person?.headline.orEmpty()
                            if (role.isBlank() && headline.isNotBlank()) TextButton({ role = headline }) { Text("Use \"$headline\" from your resume") }
                            Field(manager, { manager = it }, "Hiring manager (optional)")
                            Field(jd, { jd = it }, "Job description (optional)", singleLine = false, minLines = 4)
                        }
                        CardSection("Tone") {
                            Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                                CoverLetterTone.entries.forEach { t -> FilterChip(tone == t, { tone = t }, { Text(t.title) }) }
                            }
                        }
                    }
                }
            }
        }
    }
}

@Composable
private fun LetterEditor(container: AppContainer, initial: CoverLetter, resumes: List<Resume>, onBack: () -> Unit) {
    val repo = container.repo
    val draft = rememberDraft(initial.id, initial, container.appScope) { repo.save(it.copy(updatedAt = now())) }
    val l = draft.value
    val drafter = LocalLetterDrafter.current
    val scope = rememberCoroutineScope()
    val context = LocalContext.current
    var regenerating by remember { mutableStateOf(false) }
    var error by remember { mutableStateOf(false) }
    val resume = resumes.firstOrNull { it.id == l.resumeID }

    Scaffold(containerColor = MaterialTheme.colorScheme.background, topBar = {
        ScreenBar(l.displayTitle, onBack) {
            IconButton({
                scope.launch {
                    val bytes = runCatching { withContext(Dispatchers.Default) { CoverLetterPdf.makeData(draft.value) } }.getOrNull()
                    if (bytes == null) { error = true; return@launch }
                    ExportFiles.share(context, ExportFiles.write(context, "Cover letter ${l.displayTitle}", "pdf", bytes), "application/pdf", "Share cover letter")
                }
            }) { Icon(Icons.Default.Share, "Export PDF") }
        }
    }) { padding ->
        Column(Modifier.padding(padding).verticalScroll(rememberScrollState()).padding(16.dp), verticalArrangement = Arrangement.spacedBy(16.dp)) {
            CardSection("The job") {
                Field(l.companyName, { v -> draft.update { it.copy(companyName = v) } }, "Company")
                Field(l.role, { v -> draft.update { it.copy(role = v) } }, "Role")
                Field(l.hiringManager, { v -> draft.update { it.copy(hiringManager = v) } }, "Hiring manager (optional)")
            }
            CardSection("Letter") {
                Text("Greeting and sign-off are added for you.", style = MaterialTheme.typography.bodySmall, color = MaterialTheme.colorScheme.onSurfaceVariant)
                Field(l.body, { v -> draft.update { it.copy(body = v) } }, "Body", singleLine = false, minLines = 10)
                if (resume != null) {
                    OutlinedButton({
                        regenerating = true
                        scope.launch {
                            val body = runCatching { drafter.draft(resume, l.companyName, l.role, l.hiringManager, l.jobDescription, l.tone) }
                                .getOrElse { CoverLetterText.fallbackDraft(resume.person.headline, l.companyName, l.role, l.tone) }
                            draft.update { it.copy(body = CoverLetterText.tidy(body)) }
                            regenerating = false
                        }
                    }, enabled = !regenerating) {
                        if (regenerating) CircularProgressIndicator(Modifier.padding(2.dp), strokeWidth = 2.dp)
                        else { Icon(Icons.Default.Refresh, null); Text("  Write a new draft") }
                    }
                }
            }
            CardSection("Look") {
                Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                    CoverLetterStyle.entries.forEach { s -> FilterChip(l.style == s, { draft.update { it.copy(styleRaw = s.raw) } }, { Text(s.title) }) }
                }
                if (l.style != CoverLetterStyle.Classic) {
                    Field(l.accentHex, { v -> draft.update { it.copy(accentHex = v.trim()) } }, "Accent color (hex)")
                }
                Text("Tone for new drafts", style = MaterialTheme.typography.labelLarge)
                Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                    CoverLetterTone.entries.forEach { t -> FilterChip(l.tone == t, { draft.update { it.copy(toneRaw = t.raw) } }, { Text(t.title) }) }
                }
                Text("Paper", style = MaterialTheme.typography.labelLarge)
                Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                    PageFormat.entries.forEach { f -> FilterChip(l.pageFormatRaw == f.raw, { draft.update { it.copy(pageFormatRaw = f.raw) } }, { Text(f.displayName) }) }
                }
            }
        }
    }
    if (error) AlertDialog(onDismissRequest = { error = false }, title = { Text("Couldn't export the PDF") },
        text = { Text("Something went wrong while building the file. Try again.") }, confirmButton = { TextButton({ error = false }) { Text("OK") } })
}

