package com.resumebuilder.app.ui.resumes

import android.text.format.DateUtils
import androidx.activity.compose.rememberLauncherForActivityResult
import androidx.activity.result.contract.ActivityResultContracts
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.lazy.grid.GridCells
import androidx.compose.foundation.lazy.grid.LazyVerticalGrid
import androidx.compose.foundation.lazy.grid.items
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.Add
import androidx.compose.material.icons.filled.MoreVert
import androidx.compose.material.icons.filled.Search
import androidx.compose.material.icons.outlined.Description
import androidx.compose.material3.AlertDialog
import androidx.compose.material3.DropdownMenu
import androidx.compose.material3.DropdownMenuItem
import androidx.compose.material3.ExperimentalMaterial3Api
import androidx.compose.material3.FloatingActionButton
import androidx.compose.material3.Icon
import androidx.compose.material3.IconButton
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.OutlinedTextField
import androidx.compose.material3.Scaffold
import androidx.compose.material3.SnackbarHost
import androidx.compose.material3.SnackbarHostState
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.runtime.Composable
import androidx.compose.runtime.collectAsState
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.setValue
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.shadow
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import com.resumebuilder.app.AppContainer
import com.resumebuilder.app.data.BackupException
import com.resumebuilder.app.data.Resume
import com.resumebuilder.app.data.ResumeBackup
import com.resumebuilder.app.data.newId
import com.resumebuilder.app.render.ResumeDocument
import com.resumebuilder.app.render.ResumeStyle
import com.resumebuilder.app.starters.ResumeStarter
import com.resumebuilder.app.starters.SampleResume
import com.resumebuilder.app.render.ResumeTemplate
import com.resumebuilder.app.ui.components.EmptyState
import com.resumebuilder.app.ui.components.FreeformThumbnail
import com.resumebuilder.app.ui.components.PageThumbnail
import com.resumebuilder.app.ui.components.PrimaryButton
import com.resumebuilder.app.ui.components.ScreenBar
import kotlinx.coroutines.launch
import java.util.UUID

/** The resume library: a grid of live thumbnails. [toolbar] lets the host add account, sync and settings entries. */
@Composable
fun ResumeListScreen(container: AppContainer, onOpen: (UUID) -> Unit, extraMenu: List<Pair<String, () -> Unit>?>, trailing: @Composable () -> Unit = {}) {
    val repo = container.repo
    val resumes by repo.resumes().collectAsState(initial = emptyList())
    val scope = rememberCoroutineScope()
    val context = LocalContext.current
    val snackbar = remember { SnackbarHostState() }

    var search by remember { mutableStateOf("") }
    var searching by remember { mutableStateOf(false) }
    var showNew by remember { mutableStateOf(false) }
    var renaming by remember { mutableStateOf<Resume?>(null) }
    var deleting by remember { mutableStateOf<Resume?>(null) }
    var pendingExport by remember { mutableStateOf<List<Resume>>(emptyList()) }

    val filtered = remember(resumes, search) {
        val t = search.trim()
        if (t.isEmpty()) resumes else resumes.filter { it.title.contains(t, true) || it.person.fullName.contains(t, true) }
    }

    val exportLauncher = rememberLauncherForActivityResult(ActivityResultContracts.CreateDocument("application/json")) { uri ->
        if (uri != null) scope.launch {
            val ok = runCatching {
                val text = ResumeBackup.encode(pendingExport)
                context.contentResolver.openOutputStream(uri)?.use { it.write(text.toByteArray()) }
            }.isSuccess
            snackbar.showSnackbar(if (ok) "Backup saved." else "I couldn't create the backup file.")
        }
    }
    val importLauncher = rememberLauncherForActivityResult(ActivityResultContracts.OpenDocument()) { uri ->
        if (uri != null) scope.launch {
            val msg = try {
                val text = context.contentResolver.openInputStream(uri)?.use { String(it.readBytes()) } ?: throw BackupException("I couldn't read that file.")
                val list = ResumeBackup.decode(text)
                repo.saveResumes(list)
                if (list.size == 1) "Restored 1 resume." else "Restored ${list.size} resumes."
            } catch (e: BackupException) { e.message ?: "That file isn't a resume backup from this app." }
            catch (e: Exception) { "That file isn't a resume backup from this app." }
            snackbar.showSnackbar(msg)
        }
    }

    Scaffold(
        containerColor = MaterialTheme.colorScheme.background,
        snackbarHost = { SnackbarHost(snackbar) },
        topBar = {
            if (searching) {
                androidx.compose.foundation.layout.Row(Modifier.fillMaxWidth().padding(8.dp), verticalAlignment = androidx.compose.ui.Alignment.CenterVertically) {
                    OutlinedTextField(search, { search = it }, Modifier.weight(1f), singleLine = true, placeholder = { Text("Search resumes") })
                    TextButton({ searching = false; search = "" }) { Text("Cancel") }
                }
            } else {
                ScreenBar("Resumes", large = true) {
                    trailing()
                    IconButton({ searching = true }) { Icon(Icons.Default.Search, "Search resumes") }
                    com.resumebuilder.app.ui.components.OverflowMenu(buildList {
                        add("Back up all resumes" to { if (resumes.isNotEmpty()) { pendingExport = resumes; exportLauncher.launch("Resume Builder backup.json") } })
                        add("Restore from backup" to { importLauncher.launch(arrayOf("application/json", "text/plain", "application/octet-stream")) })
                        if (extraMenu.isNotEmpty()) { add(null); addAll(extraMenu) }
                    }, "Menu")
                }
            }
        },
        floatingActionButton = { FloatingActionButton({ showNew = true }) { Icon(Icons.Default.Add, "New resume") } }
    ) { padding ->
        com.resumebuilder.app.ui.account.SyncRefreshBox(container, Modifier.fillMaxSize().padding(padding)) {
            when {
                resumes.isEmpty() -> EmptyState(Icons.Outlined.Description, "No resumes yet",
                    "Create your first resume, or start from a sample to see how it looks.") {
                    PrimaryButton("New resume", { showNew = true }, Modifier.padding(top = 8.dp))
                }
                filtered.isEmpty() -> EmptyState(Icons.Default.Search, "No results", "No resumes match \"${search.trim()}\".")
                else -> LazyVerticalGrid(GridCells.Adaptive(160.dp), Modifier.fillMaxSize(), contentPadding = PaddingValues(16.dp),
                    horizontalArrangement = Arrangement.spacedBy(16.dp), verticalArrangement = Arrangement.spacedBy(22.dp)) {
                    items(filtered, key = { it.id.toString() }) { r ->
                        ResumeCard(r, onOpen = { onOpen(r.id) },
                            onRename = { renaming = r },
                            onDuplicate = { scope.launch { repo.save(duplicate(r)) } },
                            onExport = { pendingExport = listOf(r); exportLauncher.launch("${r.title}.json") },
                            onDelete = { deleting = r })
                    }
                }
            }
        }
    }

    if (showNew) {
        NewResumeSheet(
            onDismiss = { showNew = false },
            onCreate = { starter, template ->
                showNew = false
                scope.launch {
                    val base = starter?.build?.invoke() ?: SampleResume.blank()
                    val r = base.copy(id = newId(), theme = base.theme.copy(template = template.raw), updatedAt = java.time.Instant.now())
                    repo.save(r)
                    onOpen(r.id)
                }
            },
            onImport = { r -> showNew = false; scope.launch { repo.save(r); onOpen(r.id) } }
        )
    }
    renaming?.let { r ->
        var text by remember(r.id) { mutableStateOf(r.title) }
        AlertDialog(
            onDismissRequest = { renaming = null },
            title = { Text("Rename resume") },
            text = { com.resumebuilder.app.ui.components.Field(text, { text = it }, "Title") },
            confirmButton = { TextButton({ if (text.isNotBlank()) scope.launch { repo.save(r.copy(title = text.trim()).touched()) }; renaming = null }) { Text("Save") } },
            dismissButton = { TextButton({ renaming = null }) { Text("Cancel") } }
        )
    }
    deleting?.let { r ->
        AlertDialog(
            onDismissRequest = { deleting = null },
            title = { Text("Delete this resume?") },
            text = { Text("\"${r.title}\" will be permanently removed.") },
            confirmButton = { TextButton({ deleting = null; scope.launch { repo.deleteResume(r.id) } }) { Text("Delete") } },
            dismissButton = { TextButton({ deleting = null }) { Text("Cancel") } }
        )
    }
}

private fun duplicate(source: Resume) = source.copy(id = newId(), title = source.title + " copy", updatedAt = java.time.Instant.now())

@Composable
private fun ResumeCard(r: Resume, onOpen: () -> Unit, onRename: () -> Unit, onDuplicate: () -> Unit, onExport: () -> Unit, onDelete: () -> Unit) {
    var menu by remember { mutableStateOf(false) }
    Box {
        Column(Modifier.clickable(onClick = onOpen), verticalArrangement = Arrangement.spacedBy(10.dp)) {
            Box(Modifier.shadow(6.dp, androidx.compose.foundation.shape.RoundedCornerShape(6.dp))) {
                if (r.isFreeform) FreeformThumbnail(r, Modifier.fillMaxWidth())
                else {
                    val doc = remember(r.sections, r.person, r.photo) { ResumeDocument(r) }
                    val style = remember(r.theme) { ResumeStyle.from(r.theme) }
                    PageThumbnail(doc, style, Modifier.fillMaxWidth())
                }
            }
            Column(verticalArrangement = Arrangement.spacedBy(2.dp)) {
                Text(r.title, style = MaterialTheme.typography.titleSmall, maxLines = 1, overflow = TextOverflow.Ellipsis)
                Text("Edited " + DateUtils.getRelativeTimeSpanString(r.updatedAt.toEpochMilli(), System.currentTimeMillis(), DateUtils.MINUTE_IN_MILLIS, DateUtils.FORMAT_ABBREV_RELATIVE),
                    style = MaterialTheme.typography.bodySmall, color = MaterialTheme.colorScheme.onSurfaceVariant)
            }
        }
        // Long-press menu equivalent: a small "more" target on the card.
        Box(Modifier.align(androidx.compose.ui.Alignment.TopEnd)) {
            IconButton({ menu = true }) { Icon(androidx.compose.material.icons.Icons.Default.MoreVert, "Options for ${r.title}") }
            DropdownMenu(menu, { menu = false }) {
                DropdownMenuItem({ Text("Rename") }, { menu = false; onRename() })
                DropdownMenuItem({ Text("Duplicate") }, { menu = false; onDuplicate() })
                DropdownMenuItem({ Text("Export as JSON") }, { menu = false; onExport() })
                DropdownMenuItem({ Text("Delete") }, { menu = false; onDelete() })
            }
        }
    }
}

