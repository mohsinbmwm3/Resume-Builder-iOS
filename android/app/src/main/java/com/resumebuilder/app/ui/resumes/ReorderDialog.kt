package com.resumebuilder.app.ui.resumes

import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.items
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.ArrowDownward
import androidx.compose.material.icons.filled.ArrowUpward
import androidx.compose.material3.AlertDialog
import androidx.compose.material3.Icon
import androidx.compose.material3.IconButton
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.runtime.Composable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import com.resumebuilder.app.data.Item
import com.resumebuilder.app.data.Resume
import com.resumebuilder.app.data.Section

/** Move sections, and the entries inside them, up or down. */
@Composable
fun ReorderDialog(resume: Resume, onChange: ((Resume) -> Resume) -> Unit, onDismiss: () -> Unit) {
    AlertDialog(
        onDismissRequest = onDismiss,
        title = { Text("Reorder") },
        text = {
            LazyColumn {
                item { Text("Sections", style = MaterialTheme.typography.titleSmall, modifier = Modifier.padding(vertical = 4.dp)) }
                items(resume.sections, key = { "s" + it.uid }) { s ->
                    Row(s.title.ifEmpty { s.sectionKind.defaultTitle }, { d -> onChange { r -> r.copy(sections = r.sections.moved(s.uid, d) { it.uid }) } })
                }
                resume.sections.filter { it.sectionKind != com.resumebuilder.app.data.SectionKind.Summary && it.items.size > 1 }.forEach { s ->
                    item(key = "h" + s.uid) { Text(s.title.ifEmpty { s.sectionKind.defaultTitle }, style = MaterialTheme.typography.titleSmall,
                        modifier = Modifier.padding(top = 12.dp, bottom = 4.dp)) }
                    items(s.items, key = { "i" + it.uid }) { item ->
                        Row(label(item, s), { d -> onChange { r -> r.copy(sections = r.sections.map { sec ->
                            if (sec.uid == s.uid) sec.copy(items = sec.items.moved(item.uid, d) { it.uid }) else sec }) } })
                    }
                }
            }
        },
        confirmButton = { TextButton(onDismiss) { Text("Done") } }
    )
}

private fun label(item: Item, section: Section): String =
    item.headline.ifBlank { item.subheadline ?: "" }.ifBlank { "Untitled ${section.sectionKind.itemNoun}" }

@Composable
private fun Row(text: String, onMove: (Int) -> Unit) {
    androidx.compose.foundation.layout.Row(Modifier.fillMaxWidth(), verticalAlignment = Alignment.CenterVertically) {
        Text(text, Modifier.weight(1f), maxLines = 1, overflow = TextOverflow.Ellipsis)
        IconButton({ onMove(-1) }) { Icon(Icons.Default.ArrowUpward, "Move up") }
        IconButton({ onMove(1) }) { Icon(Icons.Default.ArrowDownward, "Move down") }
    }
}

