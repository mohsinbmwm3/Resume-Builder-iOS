package com.resumebuilder.app.ui.resumes

import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.BoxWithConstraints
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.width
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.Palette
import androidx.compose.material.icons.filled.Share
import androidx.compose.material.icons.outlined.Description
import androidx.compose.material.icons.outlined.Palette
import androidx.compose.material.icons.outlined.Visibility
import androidx.compose.material.icons.outlined.ListAlt
import androidx.compose.material3.AlertDialog
import androidx.compose.material3.HorizontalDivider
import androidx.compose.material3.Icon
import androidx.compose.material3.IconButton
import androidx.compose.material3.NavigationBar
import androidx.compose.material3.NavigationBarItem
import androidx.compose.material3.Scaffold
import androidx.compose.material3.SnackbarHost
import androidx.compose.material3.SnackbarHostState
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.SegmentedButton
import androidx.compose.runtime.Composable
import androidx.compose.runtime.collectAsState
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.unit.dp
import androidx.lifecycle.viewmodel.compose.viewModel
import com.resumebuilder.app.AppContainer
import com.resumebuilder.app.data.Resume
import com.resumebuilder.app.render.PdfExport
import com.resumebuilder.app.ui.components.Field
import com.resumebuilder.app.ui.components.OverflowMenu
import com.resumebuilder.app.ui.components.ScreenBar
import com.resumebuilder.app.util.ExportFiles
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext
import java.util.UUID

enum class EditorTab(val label: String) { Content("Content"), Design("Design"), Preview("Preview") }

/** Extra menu entries and dialogs added by other features (assistant, ATS check). */
class EditorExtras(
    val menu: (resume: Resume) -> List<Pair<String, () -> Unit>> = { emptyList() },
    val dialogs: @Composable (resume: Resume, onChange: ((Resume) -> Resume) -> Unit) -> Unit = { _, _ -> }
)

val LocalEditorExtras = androidx.compose.runtime.compositionLocalOf { EditorExtras() }

/** The editor for one resume. Phones get Content, Design and Preview tabs; wide screens show a live preview beside the editor. */
@Composable
fun EditorScreen(container: AppContainer, id: UUID, onBack: () -> Unit) {
    val vm: EditorViewModel = viewModel(key = "editor-$id", factory = EditorViewModel.Factory(container, id))
    val resume by vm.resume.collectAsState()
    val missing by vm.missing.collectAsState()
    LaunchedEffect(missing) { if (missing) onBack() }
    val r = resume ?: return

    var tab by rememberSaveable { mutableStateOf(EditorTab.Content) }
    var showRename by remember { mutableStateOf(false) }
    var showReorder by remember { mutableStateOf(false) }
    var exportError by remember { mutableStateOf(false) }
    var showAts by remember { mutableStateOf(false) }
    val context = LocalContext.current
    val scope = rememberCoroutineScope()
    val snackbar = remember { SnackbarHostState() }
    val extras = LocalEditorExtras.current

    fun exportPdf() {
        scope.launch {
            val bytes = runCatching { withContext(Dispatchers.Default) { PdfExport.makePdf(r) } }.getOrNull()
            if (bytes == null) { exportError = true; return@launch }
            val uri = ExportFiles.write(context, r.title, "pdf", bytes)
            ExportFiles.share(context, uri, "application/pdf", "Share resume")
        }
    }

    val update: ((Resume) -> Resume) -> Unit = { f -> vm.update(change = f) }

    Scaffold(
        containerColor = MaterialTheme.colorScheme.background,
        snackbarHost = { SnackbarHost(snackbar) },
        topBar = {
            ScreenBar(r.title, onBack) {
                IconButton(::exportPdf) { Icon(Icons.Default.Share, "Export PDF") }
                OverflowMenu(buildList {
                    add("Rename" to { showRename = true })
                    add("ATS check" to { showAts = true })
                    addAll(extras.menu(r))
                    add(null)
                    add(if (r.isFreeform) "Switch to structured layout" to { vm.update { it.copy(layoutMode = "structured") } }
                        else "Switch to free-form layout" to { vm.update { it.copy(layoutMode = "freeform") } })
                })
            }
        },
        bottomBar = {
            if (!r.isFreeform) {
                BoxWithConstraints { if (maxWidth < 720.dp) com.resumebuilder.app.ui.components.PillTabs(
                    EditorTab.entries.map { t ->
                        com.resumebuilder.app.ui.components.TabSpec(t.label, when (t) {
                            EditorTab.Content -> Icons.Outlined.ListAlt; EditorTab.Design -> Icons.Outlined.Palette; EditorTab.Preview -> Icons.Outlined.Visibility })
                    }, EditorTab.entries.indexOf(tab)) { tab = EditorTab.entries[it] } }
            }
        }
    ) { padding ->
        Box(Modifier.fillMaxSize().padding(padding)) {
            if (r.isFreeform) {
                FreeformEditor(r, update)
            } else {
                BoxWithConstraints(Modifier.fillMaxSize()) {
                    if (maxWidth >= 720.dp) {
                        Row(Modifier.fillMaxSize()) {
                            Box(Modifier.width(420.dp).fillMaxSize()) {
                                androidx.compose.foundation.layout.Column {
                                    androidx.compose.material3.SingleChoiceSegmentedButtonRow(Modifier.fillMaxWidth().padding(16.dp)) {
                                        listOf(EditorTab.Content, EditorTab.Design).forEachIndexed { i, t ->
                                            SegmentedButton(
                                                selected = (tab == EditorTab.Design) == (t == EditorTab.Design),
                                                onClick = { tab = t },
                                                shape = androidx.compose.material3.SegmentedButtonDefaults.itemShape(i, 2)
                                            ) { Text(t.label) }
                                        }
                                    }
                                    Box(Modifier.weight(1f)) { Panel(if (tab == EditorTab.Design) EditorTab.Design else EditorTab.Content, r, update) { showReorder = true } }
                                }
                            }
                            androidx.compose.material3.VerticalDivider()
                            Box(Modifier.weight(1f).fillMaxSize()) { PreviewPanel(r) }
                        }
                    } else {
                        Panel(tab, r, update) { showReorder = true }
                    }
                }
            }
        }
    }

    extras.dialogs(r, update)
    if (showAts) com.resumebuilder.app.ui.ats.AtsCheckScreen(r) { showAts = false }

    if (showReorder) ReorderDialog(r, update) { showReorder = false }
    if (showRename) {
        var text by remember { mutableStateOf(r.title) }
        AlertDialog(
            onDismissRequest = { showRename = false },
            title = { Text("Rename resume") },
            text = { Field(text, { text = it }, "Title") },
            confirmButton = { TextButton({ if (text.isNotBlank()) vm.update { it.copy(title = text.trim()) }; showRename = false }) { Text("Save") } },
            dismissButton = { TextButton({ showRename = false }) { Text("Cancel") } }
        )
    }
    if (exportError) {
        AlertDialog(
            onDismissRequest = { exportError = false },
            title = { Text("Couldn't export the PDF") },
            text = { Text("Something went wrong while building the file. Try again.") },
            confirmButton = { TextButton({ exportError = false }) { Text("OK") } }
        )
    }
}

@Composable
private fun Panel(tab: EditorTab, r: Resume, update: ((Resume) -> Resume) -> Unit, onReorder: () -> Unit) {
    when (tab) {
        EditorTab.Content -> ContentEditor(r, update, onReorder)
        EditorTab.Design -> DesignPanel(r, update)
        EditorTab.Preview -> PreviewPanel(r)
    }
}
