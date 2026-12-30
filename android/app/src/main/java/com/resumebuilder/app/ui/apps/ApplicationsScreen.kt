package com.resumebuilder.app.ui.apps

import android.content.Intent
import android.net.Uri
import androidx.activity.compose.BackHandler
import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.horizontalScroll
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
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.verticalScroll
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.Add
import androidx.compose.material.icons.filled.Close
import androidx.compose.material.icons.filled.Delete
import androidx.compose.material.icons.outlined.Work
import androidx.compose.material3.AlertDialog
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
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.text.input.KeyboardType
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import com.resumebuilder.app.AppContainer
import com.resumebuilder.app.data.ApplicationStatus
import com.resumebuilder.app.data.ContactValidation
import com.resumebuilder.app.data.InterviewRound
import com.resumebuilder.app.data.JobApplication
import com.resumebuilder.app.data.Resume
import com.resumebuilder.app.data.now
import com.resumebuilder.app.ui.components.CardSection
import com.resumebuilder.app.ui.components.DateTimeButton
import com.resumebuilder.app.ui.components.EmptyState
import com.resumebuilder.app.ui.components.Field
import com.resumebuilder.app.ui.components.PrimaryButton
import com.resumebuilder.app.ui.components.ScreenBar
import com.resumebuilder.app.ui.components.SoftButton
import com.resumebuilder.app.ui.components.formatDate
import com.resumebuilder.app.ui.components.formatDateTime
import com.resumebuilder.app.ui.components.rememberDraft
import kotlinx.coroutines.launch
import java.time.Instant
import java.util.UUID

/** Supplied by the ATS feature: checks a resume against a job description. */
val LocalJobCheck = androidx.compose.runtime.staticCompositionLocalOf<(@Composable (resume: Resume, jobDescription: String, onClose: () -> Unit) -> Unit)?> { null }

private val ApplicationStatus.color: Color
    get() = when (this) {
        ApplicationStatus.Wishlist -> Color(0xFF8E8E93); ApplicationStatus.Applied -> Color(0xFF0A84FF)
        ApplicationStatus.Interviewing -> Color(0xFFFF9500); ApplicationStatus.Offer -> Color(0xFF34C759)
        ApplicationStatus.Rejected -> Color(0xFFFF3B30); ApplicationStatus.Withdrawn -> Color(0xFF8E8E93)
    }

private val JobApplication.displayCompany get() = company.trim().ifEmpty { "New application" }

@Composable
fun ApplicationsScreen(container: AppContainer, trailing: @Composable () -> Unit = {}) {
    val repo = container.repo
    val applications by repo.applications().collectAsState(initial = emptyList())
    val scope = rememberCoroutineScope()
    var filter by remember { mutableStateOf<ApplicationStatus?>(null) }
    var openId by remember { mutableStateOf<UUID?>(null) }
    var deleting by remember { mutableStateOf<JobApplication?>(null) }
    BackHandler(openId != null) { openId = null }

    val open = applications.firstOrNull { it.id == openId }
    if (open != null) { ApplicationDetail(container, open) { openId = null }; return }

    val visible = applications.filter { filter == null || it.status == filter }
    fun add() = scope.launch { val a = JobApplication(); repo.save(a); openId = a.id }

    Scaffold(containerColor = MaterialTheme.colorScheme.background, topBar = { ScreenBar("Applications", large = true) { trailing() } },
        floatingActionButton = { FloatingActionButton({ add() }) { Icon(Icons.Default.Add, "Add application") } }) { padding ->
        if (applications.isEmpty()) {
            EmptyState(Icons.Outlined.Work, "No applications yet", "Track the jobs you're going after: status, interviews, and which resume you sent.", Modifier.padding(padding)) {
                PrimaryButton("Add application", { add() }, Modifier.padding(top = 8.dp))
            }
        } else Column(Modifier.padding(padding)) {
            Row(Modifier.horizontalScroll(rememberScrollState()).padding(horizontal = 16.dp, vertical = 8.dp), horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                FilterChip(filter == null, { filter = null }, { Text("All ${applications.size}") })
                ApplicationStatus.entries.forEach { s ->
                    val n = applications.count { it.status == s }
                    if (n > 0 || filter == s) FilterChip(filter == s, { filter = s }, { Text("${s.label} $n") })
                }
            }
            if (visible.isEmpty()) EmptyState(Icons.Outlined.Work, "Nothing here", "No applications with this status.")
            else LazyColumn(Modifier.fillMaxSize(), contentPadding = androidx.compose.foundation.layout.PaddingValues(16.dp), verticalArrangement = Arrangement.spacedBy(12.dp)) {
                items(visible, key = { it.id.toString() }) { a ->
                    Column(Modifier.fillMaxWidth().clip(MaterialTheme.shapes.medium).background(MaterialTheme.colorScheme.surface)
                        .clickable { openId = a.id }.padding(14.dp), verticalArrangement = Arrangement.spacedBy(4.dp)) {
                        Row(verticalAlignment = Alignment.CenterVertically) {
                            Column(Modifier.weight(1f)) {
                                Text(a.displayCompany, style = MaterialTheme.typography.titleSmall, maxLines = 1, overflow = TextOverflow.Ellipsis)
                                if (a.role.isNotBlank()) Text(a.role, style = MaterialTheme.typography.bodyMedium, maxLines = 1, overflow = TextOverflow.Ellipsis)
                            }
                            StatusPill(a.status)
                        }
                        val next = a.rounds.filter { (it.date ?: Instant.MIN) > Instant.now() }.minByOrNull { it.date ?: Instant.MAX }
                        val sub = when {
                            next?.date != null -> "${next.name} ${formatDateTime(next.date)}"
                            a.appliedDate != null -> "Applied ${formatDate(a.appliedDate)}"
                            else -> null
                        }
                        if (sub != null) Text(sub, style = MaterialTheme.typography.bodySmall, color = MaterialTheme.colorScheme.onSurfaceVariant)
                        if (a.resumeTitle.isNotBlank()) Text(a.resumeTitle, style = MaterialTheme.typography.bodySmall, color = MaterialTheme.colorScheme.onSurfaceVariant, maxLines = 1)
                        TextButton({ deleting = a }, contentPadding = androidx.compose.foundation.layout.PaddingValues(0.dp)) { Text("Delete") }
                    }
                }
            }
        }
    }
    deleting?.let { a ->
        AlertDialog(onDismissRequest = { deleting = null }, title = { Text("Delete this application?") },
            text = { Text("\"${a.displayCompany}\" will be permanently removed.") },
            confirmButton = { TextButton({ deleting = null; scope.launch { repo.deleteApplication(a.id) } }) { Text("Delete") } },
            dismissButton = { TextButton({ deleting = null }) { Text("Cancel") } })
    }
}

@Composable
fun StatusPill(status: ApplicationStatus) {
    Row(Modifier.clip(CircleShape).background(status.color.copy(alpha = 0.15f)).padding(horizontal = 10.dp, vertical = 4.dp),
        verticalAlignment = Alignment.CenterVertically) {
        Text(status.label, style = MaterialTheme.typography.labelMedium, color = status.color)
    }
}

@Composable
private fun ApplicationDetail(container: AppContainer, initial: JobApplication, onBack: () -> Unit) {
    val repo = container.repo
    val resumes by repo.resumes().collectAsState(initial = emptyList())
    val draft = rememberDraft(initial.id, initial, container.appScope) { repo.save(it.copy(updatedAt = now())) }
    val a = draft.value
    val context = LocalContext.current
    val jobCheck = LocalJobCheck.current
    var confirmDelete by remember { mutableStateOf(false) }
    var statusMenu by remember { mutableStateOf(false) }
    var resumeMenu by remember { mutableStateOf(false) }
    var checking by remember { mutableStateOf(false) }
    val sent = resumes.firstOrNull { it.id == a.resumeID }

    Scaffold(containerColor = MaterialTheme.colorScheme.background, topBar = {
        ScreenBar(a.displayCompany, onBack) { IconButton({ confirmDelete = true }) { Icon(Icons.Default.Delete, "Delete application") } }
    }) { padding ->
        Column(Modifier.padding(padding).verticalScroll(rememberScrollState()).padding(16.dp), verticalArrangement = Arrangement.spacedBy(16.dp)) {
            CardSection("Job") {
                Field(a.company, { v -> draft.update { it.copy(company = v) } }, "Company")
                Field(a.role, { v -> draft.update { it.copy(role = v) } }, "Role")
                Field(a.location, { v -> draft.update { it.copy(location = v) } }, "Location")
                Field(a.salary, { v -> draft.update { it.copy(salary = v) } }, "Salary (optional)")
                Field(a.jobURL, { v -> draft.update { it.copy(jobURL = v.trim()) } }, "Link to the posting", error = ContactValidation.urlError(a.jobURL), keyboardType = KeyboardType.Uri)
                ContactValidation.normalizedUrl(a.jobURL)?.let { url ->
                    SoftButton("Open posting", { context.startActivity(Intent(Intent.ACTION_VIEW, Uri.parse(url)).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)) })
                }
            }
            CardSection("Status") {
                Box {
                    OutlinedButton({ statusMenu = true }, Modifier.fillMaxWidth()) { Text(a.status.label) }
                    DropdownMenu(statusMenu, { statusMenu = false }) {
                        ApplicationStatus.entries.forEach { s ->
                            DropdownMenuItem({ Text(s.label) }, {
                                statusMenu = false
                                // Moving to Applied records today's date if none was set.
                                draft.update { it.copy(statusRaw = s.raw, appliedDate = if (s == ApplicationStatus.Applied && it.appliedDate == null) Instant.now() else it.appliedDate) }
                            })
                        }
                    }
                }
                if (a.status != ApplicationStatus.Wishlist) {
                    DateTimeButton("Applied", a.appliedDate, false, { v -> draft.update { it.copy(appliedDate = v) } }, Modifier.fillMaxWidth())
                }
            }
            CardSection("Resume sent") {
                Box {
                    OutlinedButton({ resumeMenu = true }, Modifier.fillMaxWidth()) { Text(sent?.title ?: a.resumeTitle.ifEmpty { "None" }) }
                    DropdownMenu(resumeMenu, { resumeMenu = false }) {
                        DropdownMenuItem({ Text("None") }, { resumeMenu = false; draft.update { it.copy(resumeID = null, resumeTitle = "") } })
                        resumes.forEach { r -> DropdownMenuItem({ Text(r.title) }, { resumeMenu = false; draft.update { it.copy(resumeID = r.id, resumeTitle = r.title) } }) }
                    }
                }
                if (sent != null && sent.title != a.resumeTitle && a.resumeTitle.isNotEmpty()) {
                    Text("This resume was renamed to \"${sent.title}\".", style = MaterialTheme.typography.bodySmall, color = MaterialTheme.colorScheme.onSurfaceVariant)
                }
            }
            CardSection("Interviews") {
                a.rounds.forEach { round ->
                    Column(verticalArrangement = Arrangement.spacedBy(8.dp)) {
                        Row(verticalAlignment = Alignment.CenterVertically) {
                            Field(round.name, { v -> draft.update { d -> d.copy(rounds = d.rounds.map { if (it.id == round.id) it.copy(name = v) else it }) } }, "Round name", Modifier.weight(1f))
                            IconButton({ draft.update { d -> d.copy(rounds = d.rounds.filter { it.id != round.id }) } }) { Icon(Icons.Default.Close, "Delete interview") }
                        }
                        DateTimeButton("When", round.date, true, { v -> draft.update { d -> d.copy(rounds = d.rounds.map { if (it.id == round.id) it.copy(date = v) else it }) } }, Modifier.fillMaxWidth())
                        Field(round.notes, { v -> draft.update { d -> d.copy(rounds = d.rounds.map { if (it.id == round.id) it.copy(notes = v) else it }) } }, "Notes", singleLine = false, minLines = 2)
                    }
                }
                SoftButton("Add interview", { draft.update { it.copy(rounds = it.rounds + InterviewRound(name = "Interview ${it.rounds.size + 1}")) } }, icon = Icons.Default.Add)
            }
            CardSection("Job description") {
                Field(a.jobDescription, { v -> draft.update { it.copy(jobDescription = v) } }, "Paste the posting", singleLine = false, minLines = 6)
                if (jobCheck != null) {
                    if (resumes.isEmpty()) Text("Create a resume first to run the check.", style = MaterialTheme.typography.bodySmall)
                    else SoftButton("Check my resume against this job", { checking = true }, Modifier.fillMaxWidth(), enabled = a.jobDescription.isNotBlank())
                }
            }
            CardSection("Notes") { Field(a.notes, { v -> draft.update { it.copy(notes = v) } }, "Notes", singleLine = false, minLines = 3) }
        }
    }
    if (checking && jobCheck != null) {
        val r = sent ?: resumes.firstOrNull()
        if (r != null) jobCheck(r, a.jobDescription) { checking = false }
    }
    if (confirmDelete) {
        AlertDialog(onDismissRequest = { confirmDelete = false }, title = { Text("Delete this application?") },
            text = { Text("\"${a.displayCompany}\" will be permanently removed.") },
            confirmButton = { TextButton({ confirmDelete = false; container.appScope.launch { repo.deleteApplication(a.id) }; onBack() }) { Text("Delete") } },
            dismissButton = { TextButton({ confirmDelete = false }) { Text("Cancel") } })
    }
}
