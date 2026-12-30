package com.resumebuilder.app.ui.career

import androidx.compose.material.icons.automirrored.filled.KeyboardArrowRight
import androidx.activity.compose.BackHandler
import androidx.compose.foundation.clickable
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.verticalScroll
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.items
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.Add
import androidx.compose.material.icons.filled.AutoFixHigh
import androidx.compose.material.icons.filled.Close
import androidx.compose.material.icons.filled.Delete
import androidx.compose.material.icons.filled.PushPin
import androidx.compose.material.icons.outlined.PushPin
import androidx.compose.material3.AlertDialog
import androidx.compose.material3.Icon
import androidx.compose.material3.IconButton
import androidx.compose.material3.LinearProgressIndicator
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Scaffold
import androidx.compose.material3.Switch
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.runtime.Composable
import androidx.compose.runtime.collectAsState
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.setValue
import androidx.compose.foundation.layout.size
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.text.input.KeyboardType
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import com.resumebuilder.app.AppContainer
import com.resumebuilder.app.career.CareerImporter
import com.resumebuilder.app.data.Achievement
import com.resumebuilder.app.data.CareerItem
import com.resumebuilder.app.data.CareerItemKind
import com.resumebuilder.app.data.CareerProfile
import com.resumebuilder.app.data.CareerSkill
import com.resumebuilder.app.data.ContactValidation
import com.resumebuilder.app.data.Resume
import com.resumebuilder.app.data.now
import com.resumebuilder.app.render.ResumeDateFormatter
import com.resumebuilder.app.ui.components.CardSection
import com.resumebuilder.app.ui.components.Field
import com.resumebuilder.app.ui.components.OverflowMenu
import com.resumebuilder.app.ui.components.PrimaryButton
import com.resumebuilder.app.ui.components.ScreenBar
import com.resumebuilder.app.ui.components.SoftButton
import com.resumebuilder.app.ui.components.rememberDraft
import com.resumebuilder.app.ui.resumes.MonthYearButton
import kotlinx.coroutines.flow.first
import kotlinx.coroutines.launch
import java.time.Instant
import java.util.UUID

/** Where the Career tab is. Sub screens sit on top of the list and close with the back button. */
private sealed class CareerPage {
    data object Profile : CareerPage()
    data class Item(val id: UUID) : CareerPage()
    data object Skills : CareerPage()
    data object Achievements : CareerPage()
    data object Tailor : CareerPage()
    data object Journal : CareerPage()
}

/** Extra career screens contributed by other features (the AI journal). */
class CareerExtras(
    val journal: (@Composable (onClose: () -> Unit) -> Unit)? = null,
    val tailor: (@Composable (onClose: () -> Unit, onCreated: (UUID) -> Unit) -> Unit)? = null
)

@Composable
fun CareerScreen(container: AppContainer, extras: CareerExtras, trailing: @Composable () -> Unit = {}, onOpenResume: (UUID) -> Unit) {
    var page by remember { mutableStateOf<CareerPage?>(null) }
    BackHandler(page != null) { page = null }

    when (val p = page) {
        null -> CareerHome(container, trailing, openItem = { page = CareerPage.Item(it) }, go = { page = it })
        CareerPage.Profile -> ProfileEditor(container) { page = null }
        is CareerPage.Item -> ItemEditor(container, p.id) { page = null }
        CareerPage.Skills -> SkillsEditor(container) { page = null }
        CareerPage.Achievements -> AchievementsList(container) { page = null }
        CareerPage.Tailor -> extras.tailor?.invoke({ page = null }) { id -> page = null; onOpenResume(id) } ?: run { page = null }
        CareerPage.Journal -> extras.journal?.invoke { page = null } ?: run { page = null }
    }
}

@Composable
private fun CareerHome(container: AppContainer, trailing: @Composable () -> Unit, openItem: (UUID) -> Unit, go: (CareerPage) -> Unit) {
    val repo = container.repo
    val profiles by repo.careerProfiles().collectAsState(initial = emptyList())
    val items by repo.careerItems().collectAsState(initial = emptyList())
    val achievements by repo.achievements().collectAsState(initial = emptyList())
    val skills by repo.careerSkills().collectAsState(initial = emptyList())
    val resumes by repo.resumes().collectAsState(initial = emptyList())
    val scope = rememberCoroutineScope()
    var message by remember { mutableStateOf<String?>(null) }
    var confirmClear by remember { mutableStateOf(false) }
    val profile = profiles.firstOrNull()
    val isEmpty = items.isEmpty() && achievements.isEmpty() && skills.isEmpty()

    androidx.compose.runtime.LaunchedEffect(profiles.isEmpty()) { if (profiles.isEmpty()) CareerImporter.profile(repo) }

    Scaffold(containerColor = MaterialTheme.colorScheme.background, topBar = {
        ScreenBar("Career", large = true) {
            trailing()
            OverflowMenu(buildList {
                if (resumes.isEmpty()) add("Create a resume first" to {})
                else resumes.forEach { r -> add("Import from: ${r.title}" to { scope.launch { message = CareerImporter.importResume(r, repo).message } }) }
                add(null)
                add("Clear career profile…" to { if (!isEmpty) confirmClear = true })
            }, "Career options")
        }
    }) { padding ->
        com.resumebuilder.app.ui.account.SyncRefreshBox(container, Modifier.fillMaxSize().padding(padding)) {
        LazyColumn(Modifier.fillMaxSize(), contentPadding = androidx.compose.foundation.layout.PaddingValues(16.dp),
            verticalArrangement = Arrangement.spacedBy(16.dp)) {
            if (profile != null) {
                if (isEmpty) item {
                    CardSection("One profile, every resume") {
                        Text("Keep your whole work history here once. Then make a resume for any job by choosing the achievements that fit it. Nothing is ever invented: a tailored resume only uses what you saved.",
                            style = MaterialTheme.typography.bodyMedium, color = MaterialTheme.colorScheme.onSurfaceVariant)
                    }
                }
                item { ProfileCard(profile, items, achievements, skills) { go(CareerPage.Profile) } }
                item { PrimaryButton("Tailor a resume to a job", { go(CareerPage.Tailor) }, enabled = !isEmpty, icon = Icons.Default.AutoFixHigh) }
                if (isEmpty) item { Text("Import a resume or add a job first.", style = MaterialTheme.typography.bodySmall, color = MaterialTheme.colorScheme.onSurfaceVariant) }
                CareerItemKind.entries.forEach { kind ->
                    val list = items.filter { it.kind == kind }.sortedWith { a, b ->
                        when {
                            a.startDate != null && b.startDate != null -> b.startDate.compareTo(a.startDate)
                            a.startDate != null -> -1
                            b.startDate != null -> 1
                            else -> b.createdAt.compareTo(a.createdAt)
                        }
                    }
                    item(kind.raw) {
                        CardSection(kind.title, outside = true) {
                            list.forEach { it2 ->
                                val count = achievements.count { a -> a.itemID == it2.id }
                                Row(Modifier.fillMaxWidth().clickable { openItem(it2.id) }.padding(vertical = 4.dp), verticalAlignment = Alignment.CenterVertically) {
                                    Column(Modifier.weight(1f)) {
                                        Text(it2.displayTitle, style = MaterialTheme.typography.titleSmall, maxLines = 1, overflow = TextOverflow.Ellipsis)
                                        Text(dateText(it2) + if (count > 0) "  •  $count ${if (count == 1) "achievement" else "achievements"}" else "",
                                            style = MaterialTheme.typography.bodySmall, color = MaterialTheme.colorScheme.onSurfaceVariant, maxLines = 1)
                                    }
                                    Icon(Icons.AutoMirrored.Filled.KeyboardArrowRight, null, tint = MaterialTheme.colorScheme.onSurfaceVariant)
                                }
                                androidx.compose.material3.HorizontalDivider(color = MaterialTheme.colorScheme.onSurface.copy(alpha = 0.08f))
                            }
                            Row(Modifier.fillMaxWidth().clickable {
                                scope.launch { val n = CareerItem(kindRaw = kind.raw); repo.save(n); openItem(n.id) }
                            }.padding(vertical = 4.dp), verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                                Icon(Icons.Default.Add, null, tint = MaterialTheme.colorScheme.primary, modifier = Modifier.size(20.dp))
                                Text("Add ${kind.singular}", color = MaterialTheme.colorScheme.primary, style = MaterialTheme.typography.titleSmall)
                            }
                        }
                    }
                }
                item {
                    CardSection("Skills and achievements", outside = true) {
                        NavRow("Skills", skills.size.toString()) { go(CareerPage.Skills) }
                        NavRow("Career journal", "") { go(CareerPage.Journal) }
                        NavRow("All achievements", achievements.size.toString()) { go(CareerPage.Achievements) }
                    }
                }
            }
        }
        }
    }

    message?.let { m ->
        AlertDialog(onDismissRequest = { message = null }, title = { Text("Career profile") }, text = { Text(m) },
            confirmButton = { TextButton({ message = null }) { Text("OK") } })
    }
    if (confirmClear) {
        AlertDialog(
            onDismissRequest = { confirmClear = false },
            title = { Text("Clear your career profile?") },
            text = { Text("This deletes your saved jobs, education, skills and achievements from the profile. Your resumes, cover letters and applications aren't touched. You can import a resume to rebuild it.") },
            confirmButton = { TextButton({
                confirmClear = false
                scope.launch {
                    items.forEach { repo.deleteCareerItem(it.id) }
                    achievements.forEach { repo.deleteAchievement(it.id) }
                    skills.forEach { repo.deleteCareerSkill(it.id) }
                }
            }) { Text("Clear everything") } },
            dismissButton = { TextButton({ confirmClear = false }) { Text("Cancel") } }
        )
    }
}

private fun dateText(item: CareerItem): String {
    val start = item.startDate ?: return "No dates"
    val end = item.endDate?.let { ResumeDateFormatter.month(it) } ?: "Present"
    return "${ResumeDateFormatter.month(start)} to $end"
}

@Composable
private fun NavRow(title: String, value: String, onClick: () -> Unit) {
    Row(Modifier.fillMaxWidth().clickable(onClick = onClick).padding(vertical = 10.dp), horizontalArrangement = Arrangement.SpaceBetween) {
        Text(title)
        Row(verticalAlignment = Alignment.CenterVertically) {
            Text(value, color = MaterialTheme.colorScheme.onSurfaceVariant)
            Icon(Icons.AutoMirrored.Filled.KeyboardArrowRight, null, tint = MaterialTheme.colorScheme.onSurfaceVariant)
        }
    }
}

@Composable
private fun ProfileCard(profile: CareerProfile, items: List<CareerItem>, achievements: List<Achievement>, skills: List<CareerSkill>, onEdit: () -> Unit) {
    val p = profile.person
    fun has(s: String) = s.isNotBlank()
    val steps = listOf(
        "add your name and headline" to (has(p.fullName) && has(p.headline)),
        "add an email or phone number" to (has(p.email) || has(p.phone)),
        "write a short summary" to has(profile.summary),
        "add a job" to items.any { it.kind == CareerItemKind.Job },
        "add your education" to items.any { it.kind == CareerItemKind.Education },
        "add at least 5 achievements" to (achievements.size >= 5),
        "add at least 5 skills" to (skills.size >= 5)
    )
    val done = steps.count { it.second }
    CardSection("Your profile") {
        Column(Modifier.fillMaxWidth().clickable(onClick = onEdit)) {
            Text(p.fullName.ifEmpty { "Add your details" }, style = MaterialTheme.typography.titleMedium)
            Text(p.headline.ifEmpty { "Name, headline, contact and summary" }, color = MaterialTheme.colorScheme.onSurfaceVariant)
        }
        Row(Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.SpaceBetween) {
            Text("Profile strength"); Text("$done of ${steps.size}", color = MaterialTheme.colorScheme.onSurfaceVariant)
        }
        LinearProgressIndicator(progress = { done.toFloat() / steps.size }, Modifier.fillMaxWidth())
        val next = steps.firstOrNull { !it.second }
        Text(if (next != null) "Next: ${next.first}" else "Your profile is ready to tailor.",
            style = MaterialTheme.typography.bodySmall, color = MaterialTheme.colorScheme.onSurfaceVariant)
    }
}

// MARK: Editors

@Composable
private fun ProfileEditor(container: AppContainer, onBack: () -> Unit) {
    val profiles by container.repo.careerProfiles().collectAsState(initial = emptyList())
    val initial = profiles.firstOrNull() ?: return
    val draft = rememberDraft(initial.id, initial, container.appScope) { container.repo.save(it.copy(updatedAt = now())) }
    val p = draft.value
    Scaffold(containerColor = MaterialTheme.colorScheme.background, topBar = { ScreenBar("Your details", onBack) }) { padding ->
        Column(Modifier.padding(padding).padding(16.dp).verticalScroll(rememberScrollState()), verticalArrangement = Arrangement.spacedBy(16.dp)) {
            CardSection("About you") {
                Field(p.person.fullName, { v -> draft.update { it.copy(person = it.person.copy(fullName = v)) } }, "Full name")
                Field(p.person.headline, { v -> draft.update { it.copy(person = it.person.copy(headline = v)) } }, "Headline, for example Senior Nurse")
                Field(p.person.email, { v -> draft.update { it.copy(person = it.person.copy(email = ContactValidation.sanitizeEmail(v))) } }, "Email",
                    error = ContactValidation.emailError(p.person.email), keyboardType = KeyboardType.Email)
                Field(p.person.phone, { v -> draft.update { it.copy(person = it.person.copy(phone = ContactValidation.sanitizePhone(v))) } }, "Phone",
                    error = ContactValidation.phoneError(p.person.phone), keyboardType = KeyboardType.Phone)
                Field(p.person.location, { v -> draft.update { it.copy(person = it.person.copy(location = v)) } }, "Location")
            }
            CardSection("Summary") {
                Field(p.summary, { v -> draft.update { it.copy(summary = v) } }, "Summary", singleLine = false, minLines = 5)
                Text("Two to four sentences. Tailored resumes use this as written.", style = MaterialTheme.typography.bodySmall,
                    color = MaterialTheme.colorScheme.onSurfaceVariant)
            }
        }
    }
}

@Composable
private fun ItemEditor(container: AppContainer, id: UUID, onBack: () -> Unit) {
    val repo = container.repo
    val items by repo.careerItems().collectAsState(initial = emptyList())
    val achievements by repo.achievements().collectAsState(initial = emptyList())
    val initial = items.firstOrNull { it.id == id } ?: return
    val draft = rememberDraft(id, initial, container.appScope) { repo.save(it.copy(updatedAt = now())) }
    val item = draft.value
    val kind = item.kind
    val mine = achievements.filter { it.itemID == id }.sortedBy { it.createdAt }
    val scope = rememberCoroutineScope()
    var confirmDelete by remember { mutableStateOf(false) }

    Scaffold(containerColor = MaterialTheme.colorScheme.background, topBar = {
        ScreenBar(kind.singular.replaceFirstChar { it.uppercase() }, onBack) {
            IconButton({ confirmDelete = true }) { Icon(Icons.Default.Delete, "Delete") }
        }
    }) { padding ->
        Column(Modifier.padding(padding).padding(16.dp).verticalScroll(rememberScrollState()), verticalArrangement = Arrangement.spacedBy(16.dp)) {
            CardSection(kind.singular.replaceFirstChar { it.uppercase() }) {
                Field(item.organization, { v -> draft.update { it.copy(organization = v) } }, kind.orgLabel)
                Field(item.title, { v -> draft.update { it.copy(title = v) } }, kind.titleLabel)
                if (kind == CareerItemKind.Job || kind == CareerItemKind.Education) Field(item.location, { v -> draft.update { it.copy(location = v) } }, "Location")
            }
            CardSection("Dates") {
                val show = item.startDate != null || item.endDate != null
                Row(Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.SpaceBetween, verticalAlignment = Alignment.CenterVertically) {
                    Text("Show dates")
                    Switch(show, { on -> draft.update { if (on) it.copy(startDate = Instant.now()) else it.copy(startDate = null, endDate = null) } })
                }
                if (show) {
                    MonthYearButton("Start", item.startDate, { v -> draft.update { it.copy(startDate = v) } }, Modifier.fillMaxWidth())
                    Row(Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.SpaceBetween, verticalAlignment = Alignment.CenterVertically) {
                        Text("Present")
                        Switch(item.endDate == null, { present -> draft.update { it.copy(endDate = if (present) null else Instant.now()) } })
                    }
                    if (item.endDate != null) MonthYearButton("End", item.endDate, { v -> draft.update { it.copy(endDate = v) } }, Modifier.fillMaxWidth())
                }
            }
            if (kind == CareerItemKind.Job || kind == CareerItemKind.Project) {
                CardSection("Achievements") {
                    mine.forEach { a -> AchievementField(container, a) }
                    SoftButton("Add achievement", { scope.launch { repo.save(Achievement(itemID = id)) } }, icon = Icons.Default.Add)
                    Text("One result per line, starting with a verb. Pin the ones you always want to show. Tags help match them to jobs, for example GraphQL or leadership.",
                        style = MaterialTheme.typography.bodySmall, color = MaterialTheme.colorScheme.onSurfaceVariant)
                }
            }
        }
    }
    if (confirmDelete) {
        AlertDialog(
            onDismissRequest = { confirmDelete = false },
            title = { Text("Delete this ${kind.singular}?") },
            text = { Text("Its achievements are kept as general achievements.") },
            confirmButton = { TextButton({
                confirmDelete = false
                scope.launch {
                    mine.forEach { repo.save(it.copy(itemID = null, updatedAt = now())) }
                    repo.deleteCareerItem(id)
                }
                onBack()
            }) { Text("Delete") } },
            dismissButton = { TextButton({ confirmDelete = false }) { Text("Cancel") } }
        )
    }
}

@Composable
private fun AchievementField(container: AppContainer, a: Achievement) {
    val draft = rememberDraft(a.id, a, container.appScope) { container.repo.save(it.copy(updatedAt = now())) }
    val v = draft.value
    var tags by remember(a.id) { mutableStateOf(v.tags.joinToString(", ")) }
    Column(verticalArrangement = Arrangement.spacedBy(6.dp)) {
        Row(verticalAlignment = Alignment.Top) {
            Field(v.text, { t -> draft.update { it.copy(text = t) } }, "What did you achieve?", Modifier.weight(1f), singleLine = false)
            IconButton({ draft.update { it.copy(isPinned = !it.isPinned) } }) {
                Icon(if (v.isPinned) Icons.Default.PushPin else Icons.Outlined.PushPin, if (v.isPinned) "Unpin" else "Pin")
            }
            IconButton({ container.appScope.launch { container.repo.deleteAchievement(a.id) } }) { Icon(Icons.Default.Close, "Delete achievement") }
        }
        Field(tags, { t ->
            tags = t
            draft.update { it.copy(tags = t.split(',').map { s -> s.trim() }.filter { s -> s.isNotEmpty() }) }
        }, "Tags, comma separated")
    }
}

@Composable
private fun SkillsEditor(container: AppContainer, onBack: () -> Unit) {
    val repo = container.repo
    val skills by repo.careerSkills().collectAsState(initial = emptyList())
    val scope = rememberCoroutineScope()
    var group by remember { mutableStateOf("") }
    var names by remember { mutableStateOf("") }
    val grouped = skills.groupBy { it.group.ifBlank { "Skills" } }

    Scaffold(containerColor = MaterialTheme.colorScheme.background, topBar = { ScreenBar("Skills", onBack) }) { padding ->
        LazyColumn(Modifier.padding(padding).fillMaxSize(), contentPadding = androidx.compose.foundation.layout.PaddingValues(16.dp),
            verticalArrangement = Arrangement.spacedBy(16.dp)) {
            item {
                CardSection("Add skills") {
                    Field(group, { group = it }, "Group, for example Mobile")
                    Field(names, { names = it }, "Skills, comma separated")
                    SoftButton("Add", {
                        val parts = names.split(',', ';').map { it.trim() }.filter { it.isNotEmpty() }
                        scope.launch {
                            val known = repo.careerSkills().first().map { CareerImporter.key(it.name) }.toMutableSet()
                            for (n in parts) if (known.add(CareerImporter.key(n))) repo.save(CareerSkill(name = n, group = group.trim().ifEmpty { "Skills" }))
                        }
                        names = ""
                    }, enabled = names.isNotBlank())
                }
            }
            grouped.forEach { (g, list) ->
                item(g) {
                    CardSection(g) {
                        list.forEach { s ->
                            Row(Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.SpaceBetween, verticalAlignment = Alignment.CenterVertically) {
                                Text(s.name)
                                IconButton({ scope.launch { repo.deleteCareerSkill(s.id) } }) { Icon(Icons.Default.Close, "Delete ${s.name}") }
                            }
                        }
                    }
                }
            }
        }
    }
}

@Composable
private fun AchievementsList(container: AppContainer, onBack: () -> Unit) {
    val repo = container.repo
    val achievements by repo.achievements().collectAsState(initial = emptyList())
    val items by repo.careerItems().collectAsState(initial = emptyList())
    val scope = rememberCoroutineScope()
    Scaffold(containerColor = MaterialTheme.colorScheme.background, topBar = {
        ScreenBar("All achievements", onBack) {
            IconButton({ scope.launch { repo.save(Achievement()) } }) { Icon(Icons.Default.Add, "Add achievement") }
        }
    }) { padding ->
        if (achievements.isEmpty()) {
            com.resumebuilder.app.ui.components.EmptyState(Icons.Default.Add, "No achievements yet",
                "Add them to a job, or tap plus to add a general one.", Modifier.padding(padding))
        } else {
            LazyColumn(Modifier.padding(padding).fillMaxSize(), contentPadding = androidx.compose.foundation.layout.PaddingValues(16.dp),
                verticalArrangement = Arrangement.spacedBy(16.dp)) {
                items(achievements.sortedByDescending { it.createdAt }, key = { it.id.toString() }) { a ->
                    Column(verticalArrangement = Arrangement.spacedBy(2.dp)) {
                        AchievementField(container, a)
                        val label = items.firstOrNull { it.id == a.itemID }?.displayTitle ?: "General"
                        Text(label, style = MaterialTheme.typography.labelSmall, color = MaterialTheme.colorScheme.onSurfaceVariant)
                    }
                }
            }
        }
    }
}
