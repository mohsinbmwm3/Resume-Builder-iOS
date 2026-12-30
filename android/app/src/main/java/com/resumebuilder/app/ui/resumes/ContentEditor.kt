package com.resumebuilder.app.ui.resumes

import android.graphics.BitmapFactory
import androidx.activity.compose.rememberLauncherForActivityResult
import androidx.activity.result.PickVisualMediaRequest
import androidx.activity.result.contract.ActivityResultContracts
import androidx.compose.foundation.Image
import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.Add
import androidx.compose.material.icons.filled.Close
import androidx.compose.material.icons.filled.Link
import androidx.compose.material.icons.filled.Person
import androidx.compose.material.icons.filled.SwapVert
import androidx.compose.material.icons.filled.Visibility
import androidx.compose.material.icons.filled.VisibilityOff
import androidx.compose.material3.AlertDialog
import androidx.compose.material3.DropdownMenu
import androidx.compose.material3.DropdownMenuItem
import androidx.compose.material3.Icon
import androidx.compose.material3.IconButton
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Switch
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.asImageBitmap
import androidx.compose.ui.layout.ContentScale
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.text.input.KeyboardType
import androidx.compose.ui.unit.dp
import com.resumebuilder.app.data.ContactValidation
import com.resumebuilder.app.data.Item
import com.resumebuilder.app.data.LinkItem
import com.resumebuilder.app.data.Person
import com.resumebuilder.app.data.Resume
import com.resumebuilder.app.data.Section
import com.resumebuilder.app.data.SectionKind
import com.resumebuilder.app.render.PhotoImport
import com.resumebuilder.app.render.ResumeTemplate
import com.resumebuilder.app.ui.components.CardSection
import com.resumebuilder.app.ui.components.Field
import com.resumebuilder.app.ui.components.OverflowMenu
import com.resumebuilder.app.ui.components.SoftButton
import java.util.UUID

/** Hook points so the AI and voice features can add their buttons without this file knowing about them. */
class EditorAddOns(
    val summaryTools: @Composable (resume: Resume, onText: (String) -> Unit) -> Unit = { _, _ -> },
    val headlineTools: @Composable (resume: Resume, onText: (String) -> Unit) -> Unit = { _, _ -> },
    /** Item level: for example "speak a bullet". [onBullets] adds new lines. */
    val bulletTools: @Composable (resume: Resume, item: Item, section: Section, onBullets: (List<String>) -> Unit) -> Unit = { _, _, _, _ -> },
    /** One existing detail point: for example "improve wording". */
    val bulletTextTools: @Composable (resume: Resume, item: Item, text: String, onText: (String) -> Unit) -> Unit = { _, _, _, _ -> }
)

val LocalEditorAddOns = androidx.compose.runtime.staticCompositionLocalOf { EditorAddOns() }

@Composable
fun ContentEditor(resume: Resume, onChange: ((Resume) -> Resume) -> Unit, onReorder: () -> Unit) {
    var addSection by remember { mutableStateOf(false) }
    var deleting by remember { mutableStateOf<Section?>(null) }

    LazyColumn(Modifier.fillMaxSize(), contentPadding = androidx.compose.foundation.layout.PaddingValues(16.dp),
        verticalArrangement = Arrangement.spacedBy(16.dp)) {
        item("profile") { ProfileCard(resume, onChange) }
        if (resume.theme.template.let { ResumeTemplate.from(it) }.supportsPhoto) item("photo") { PhotoCard(resume, onChange) }
        item("links") { LinksCard(resume.person.links) { links -> onChange { it.copy(person = it.person.copy(links = links)) } } }
        items(resume.sections, key = { it.uid }) { section ->
            SectionCard(
                section = section,
                resume = resume,
                onChange = { updated -> onChange { r -> r.copy(sections = r.sections.map { if (it.uid == section.uid) updated else it }) } },
                onMove = { delta -> onChange { r -> r.copy(sections = r.sections.moved(section.uid, delta) { it.uid }) } },
                onDelete = { deleting = section }
            )
        }
        item("add") {
            Column(verticalArrangement = Arrangement.spacedBy(8.dp)) {
                SoftButton("Add new section", { addSection = true }, Modifier.fillMaxWidth(), icon = Icons.Default.Add)
                if (resume.sections.size > 1 || resume.sections.any { it.items.size > 1 }) {
                    SoftButton("Reorder sections and entries", onReorder, Modifier.fillMaxWidth(), icon = Icons.Default.SwapVert)
                }
            }
        }
    }

    if (addSection) {
        AlertDialog(
            onDismissRequest = { addSection = false },
            title = { Text("Add a section") },
            text = {
                Column {
                    SectionKind.entries.forEach { kind ->
                        TextButton({
                            addSection = false
                            onChange { r ->
                                val starter = if (kind == SectionKind.Summary) listOf(Item(headline = "")) else emptyList()
                                r.copy(sections = r.sections + Section(kind.raw, kind.defaultTitle, items = starter))
                            }
                        }, Modifier.fillMaxWidth()) { Text(kind.defaultTitle, Modifier.fillMaxWidth()) }
                    }
                }
            },
            confirmButton = {},
            dismissButton = { TextButton({ addSection = false }) { Text("Cancel") } }
        )
    }
    deleting?.let { s ->
        AlertDialog(
            onDismissRequest = { deleting = null },
            title = { Text("Delete this section?") },
            text = { Text("\"${s.title}\" and everything in it will be removed.") },
            confirmButton = { TextButton({ deleting = null; onChange { r -> r.copy(sections = r.sections.filter { it.uid != s.uid }) } }) { Text("Delete") } },
            dismissButton = { TextButton({ deleting = null }) { Text("Cancel") } }
        )
    }
}

/** Moves the element with the given key up or down one place. */
fun <T> List<T>.moved(key: String, delta: Int, keyOf: (T) -> String): List<T> {
    val i = indexOfFirst { keyOf(it) == key }
    val j = i + delta
    if (i < 0 || j !in indices) return this
    return toMutableList().also { val t = it[i]; it[i] = it[j]; it[j] = t }
}

// MARK: Profile

@Composable
private fun ProfileCard(resume: Resume, onChange: ((Resume) -> Resume) -> Unit) {
    val p = resume.person
    fun set(f: (Person) -> Person) = onChange { it.copy(person = f(it.person)) }
    val addOns = LocalEditorAddOns.current
    CardSection("Profile", Icons.Default.Person) {
        Field(p.fullName, { v -> set { it.copy(fullName = v) } }, "Full name")
        Field(p.headline, { v -> set { it.copy(headline = v) } }, "Headline", placeholder = "For example, Registered Nurse",
            trailing = { Row { addOns.headlineTools(resume) { text -> set { it.copy(headline = text) } } } })
        Field(p.email, { v -> set { it.copy(email = ContactValidation.sanitizeEmail(v)) } }, "Email",
            error = ContactValidation.emailError(p.email), keyboardType = KeyboardType.Email)
        Field(p.phone, { v -> set { it.copy(phone = ContactValidation.sanitizePhone(v)) } }, "Phone",
            error = ContactValidation.phoneError(p.phone), keyboardType = KeyboardType.Phone)
        Field(p.location, { v -> set { it.copy(location = v) } }, "Location")
    }
}

@Composable
private fun PhotoCard(resume: Resume, onChange: ((Resume) -> Resume) -> Unit) {
    val context = LocalContext.current
    val pick = rememberLauncherForActivityResult(ActivityResultContracts.PickVisualMedia()) { uri ->
        if (uri != null) {
            val bytes = runCatching { context.contentResolver.openInputStream(uri)?.use { it.readBytes() } }.getOrNull()
            val prepared = runCatching { bytes?.let { PhotoImport.prepare(it) } }.getOrNull()
            if (prepared != null) onChange { it.copy(photo = prepared) }
        }
    }
    val camera = rememberLauncherForActivityResult(ActivityResultContracts.TakePicturePreview()) { bmp ->
        if (bmp != null) PhotoImport.prepare(bmp)?.let { data -> onChange { it.copy(photo = data) } }
    }
    CardSection("Photo", Icons.Default.Person) {
        Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(16.dp)) {
            val bmp = remember(resume.photo) { resume.photo?.let { BitmapFactory.decodeByteArray(it, 0, it.size) } }
            Box(Modifier.size(72.dp).clip(CircleShape).background(MaterialTheme.colorScheme.surfaceVariant), contentAlignment = Alignment.Center) {
                if (bmp != null) Image(bmp.asImageBitmap(), "Profile photo", Modifier.fillMaxSize(), contentScale = ContentScale.Crop)
                else Icon(Icons.Default.Person, "No photo", tint = MaterialTheme.colorScheme.onSurfaceVariant)
            }
            Column(verticalArrangement = Arrangement.spacedBy(6.dp)) {
                SoftButton(if (resume.photo == null) "Choose photo" else "Change photo",
                    { pick.launch(PickVisualMediaRequest(ActivityResultContracts.PickVisualMedia.ImageOnly)) })
                Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                    SoftButton("Take photo", { camera.launch(null) })
                    if (resume.photo != null) TextButton({ onChange { it.copy(photo = null) } }) { Text("Remove") }
                }
            }
        }
        Text("${ResumeTemplate.from(resume.theme.template).displayName} has a spot for your photo. Square, well-lit headshots work best.",
            style = MaterialTheme.typography.bodySmall, color = MaterialTheme.colorScheme.onSurfaceVariant)
    }
}

@Composable
private fun LinksCard(links: List<LinkItem>, onChange: (List<LinkItem>) -> Unit) {
    var menu by remember { mutableStateOf(false) }
    CardSection("Links", Icons.Default.Link) {
        if (links.isEmpty()) {
            Text("Add LinkedIn, GitHub, a portfolio, or anything else recruiters should see.",
                style = MaterialTheme.typography.bodySmall, color = MaterialTheme.colorScheme.onSurfaceVariant)
        }
        links.forEach { link ->
            Row(verticalAlignment = Alignment.Top, horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                Column(Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(8.dp)) {
                    Field(link.label, { v -> onChange(links.map { if (it.id == link.id) it.copy(label = v) else it }) }, "Label")
                    Field(link.url, { v -> onChange(links.map { if (it.id == link.id) it.copy(url = v) else it }) }, "Web address",
                        error = ContactValidation.urlError(link.url), keyboardType = KeyboardType.Uri)
                }
                IconButton({ onChange(links.filter { it.id != link.id }) }) { Icon(Icons.Default.Close, "Delete link") }
            }
        }
        Box {
            SoftButton("Add link", { menu = true }, icon = Icons.Default.Add)
            DropdownMenu(menu, { menu = false }) {
                listOf("LinkedIn" to "https://linkedin.com/in/", "GitHub" to "https://github.com/",
                    "Portfolio" to "https://", "Other" to "https://").forEach { (label, url) ->
                    DropdownMenuItem({ Text(label) }, { menu = false; onChange(links + LinkItem(label = if (label == "Other") "" else label, url = url)) })
                }
            }
        }
    }
}

// MARK: Sections

@Composable
private fun SectionCard(section: Section, resume: Resume, onChange: (Section) -> Unit, onMove: (Int) -> Unit, onDelete: () -> Unit) {
    val kind = section.sectionKind
    val addOns = LocalEditorAddOns.current
    CardSection(section.title.ifEmpty { kind.defaultTitle }) {
        Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(4.dp)) {
            Field(section.title, { onChange(section.copy(title = it)) }, "Section title", Modifier.weight(1f))
            IconButton({ onChange(section.copy(isVisible = !section.isVisible)) }) {
                Icon(if (section.isVisible) Icons.Default.Visibility else Icons.Default.VisibilityOff,
                    if (section.isVisible) "Hide section" else "Show section")
            }
            OverflowMenu(listOf("Move up" to { onMove(-1) }, "Move down" to { onMove(1) }, null, "Delete section" to onDelete), "Section options")
        }
        if (!section.isVisible) {
            Text("Hidden sections are left out of the resume.", style = MaterialTheme.typography.bodySmall,
                color = MaterialTheme.colorScheme.onSurfaceVariant)
        }
        if (kind == SectionKind.Summary) {
            val item = section.items.firstOrNull() ?: Item(headline = "")
            Text("Two to four sentences about your experience and goals. Leave a blank line to start a new paragraph.",
                style = MaterialTheme.typography.bodySmall, color = MaterialTheme.colorScheme.onSurfaceVariant)
            Field(item.headline, { v -> onChange(section.copy(items = listOf(item.copy(headline = v)) + section.items.drop(1))) },
                "Summary", singleLine = false, minLines = 5)
            addOns.summaryTools(resume) { text -> onChange(section.copy(items = listOf(item.copy(headline = text)) + section.items.drop(1))) }
        } else {
            section.items.forEachIndexed { index, item ->
                ItemCard(
                    item = item, section = section, resume = resume,
                    onChange = { updated -> onChange(section.copy(items = section.items.map { if (it.uid == item.uid) updated else it })) },
                    onMove = { d -> onChange(section.copy(items = section.items.moved(item.uid, d) { it.uid })) },
                    onDuplicate = {
                        val copy = item.copy(uid = UUID.randomUUID().toString())
                        onChange(section.copy(items = section.items.toMutableList().also { it.add(index + 1, copy) }))
                    },
                    onDelete = { onChange(section.copy(items = section.items.filter { it.uid != item.uid })) }
                )
            }
            SoftButton("Add ${kind.itemNoun}", { onChange(section.copy(items = section.items + Item(headline = ""))) }, icon = Icons.Default.Add)
        }
    }
}

@Composable
private fun ItemCard(item: Item, section: Section, resume: Resume, onChange: (Item) -> Unit, onMove: (Int) -> Unit,
                     onDuplicate: () -> Unit, onDelete: () -> Unit) {
    val kind = section.sectionKind
    val addOns = LocalEditorAddOns.current
    Column(
        Modifier.fillMaxWidth().clip(MaterialTheme.shapes.small).background(MaterialTheme.colorScheme.surfaceVariant).padding(12.dp),
        verticalArrangement = Arrangement.spacedBy(10.dp)
    ) {
        Row(verticalAlignment = Alignment.CenterVertically) {
            Field(item.headline, { onChange(item.copy(headline = it)) }, kind.headlinePlaceholder, Modifier.weight(1f))
            OverflowMenu(listOf("Move up" to { onMove(-1) }, "Move down" to { onMove(1) }, "Duplicate" to onDuplicate, null, "Delete" to onDelete), "Item options")
        }
        Field(item.subheadline ?: "", { onChange(item.copy(subheadline = it)) }, kind.subheadlinePlaceholder)
        if (kind.supportsLocation) Field(item.location ?: "", { onChange(item.copy(location = it)) }, "Location")
        if (kind.supportsDates) {
            val showDates = item.startDate != null || item.endDate != null
            Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.SpaceBetween, modifier = Modifier.fillMaxWidth()) {
                Text("Show dates")
                Switch(showDates, { on ->
                    onChange(if (on) item.copy(startDate = java.time.Instant.now()) else item.copy(startDate = null, endDate = null))
                })
            }
            if (showDates) {
                MonthYearButton("Start", item.startDate, { onChange(item.copy(startDate = it)) }, Modifier.fillMaxWidth())
                Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.SpaceBetween, modifier = Modifier.fillMaxWidth()) {
                    Text("Present")
                    Switch(item.endDate == null, { present -> onChange(item.copy(endDate = if (present) null else java.time.Instant.now())) })
                }
                if (item.endDate != null) MonthYearButton("End", item.endDate, { onChange(item.copy(endDate = it)) }, Modifier.fillMaxWidth())
            }
        }
        Text(kind.bulletsLabel, style = MaterialTheme.typography.labelLarge)
        item.bullets.forEachIndexed { i, b ->
            Row(verticalAlignment = Alignment.Top, horizontalArrangement = Arrangement.spacedBy(4.dp)) {
                Text("•", Modifier.padding(top = 18.dp))
                Field(b, { v -> onChange(item.copy(bullets = item.bullets.toMutableList().also { it[i] = v })) },
                    if (kind == SectionKind.Skills) "Skill line" else "Detail point", Modifier.weight(1f), singleLine = false)
                Column {
                    IconButton({ onChange(item.copy(bullets = item.bullets.toMutableList().also { it.removeAt(i) })) }) { Icon(Icons.Default.Close, "Remove detail point") }
                    if (kind != SectionKind.Skills) addOns.bulletTextTools(resume, item, b) { v -> onChange(item.copy(bullets = item.bullets.toMutableList().also { it[i] = v })) }
                }
            }
        }
        Row(horizontalArrangement = Arrangement.spacedBy(8.dp), verticalAlignment = Alignment.CenterVertically) {
            SoftButton("Add ${if (kind == SectionKind.Skills) "skill line" else "detail"}",
                { onChange(item.copy(bullets = item.bullets + "")) }, icon = Icons.Default.Add)
        }
        addOns.bulletTools(resume, item, section) { lines -> onChange(item.copy(bullets = item.bullets + lines)) }
    }
}
