package com.resumebuilder.app.ui.ai

import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.DropdownMenu
import androidx.compose.material3.DropdownMenuItem
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.OutlinedButton
import androidx.compose.material3.Scaffold
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.collectAsState
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.unit.dp
import com.resumebuilder.app.AppContainer
import com.resumebuilder.app.ai.SpeechTarget
import com.resumebuilder.app.data.Achievement
import com.resumebuilder.app.data.CareerItemKind
import com.resumebuilder.app.ui.components.CardSection
import com.resumebuilder.app.ui.components.Field
import com.resumebuilder.app.ui.components.PrimaryButton
import com.resumebuilder.app.ui.components.ScreenBar
import com.resumebuilder.app.ui.components.formatDate
import kotlinx.coroutines.delay
import kotlinx.coroutines.launch
import java.util.UUID

/** A quick place to log a win. Speak or type it, add tags, and it's saved to your career profile. */
@Composable
fun JournalScreen(container: AppContainer, onBack: () -> Unit) {
    val repo = container.repo
    val all by repo.achievements().collectAsState(initial = emptyList())
    val items by repo.careerItems().collectAsState(initial = emptyList())
    val scope = rememberCoroutineScope()
    var text by remember { mutableStateOf("") }
    var tags by remember { mutableStateOf("") }
    var itemId by remember { mutableStateOf<UUID?>(null) }
    var menu by remember { mutableStateOf(false) }
    var saved by remember { mutableStateOf(false) }
    val entries = all.filter { it.sourceRaw == "journal" }.sortedByDescending { it.createdAt }
    val places = items.filter { it.kind == CareerItemKind.Job || it.kind == CareerItemKind.Project }.sortedByDescending { it.startDate }
    val chosen = items.firstOrNull { it.id == itemId }
    val journalContext = { chosen?.let { "Role: ${it.title} at ${it.organization}" } ?: "" }

    LaunchedEffect(saved) { if (saved) { delay(1800); saved = false } }

    Scaffold(containerColor = MaterialTheme.colorScheme.background, topBar = { ScreenBar("Career journal", onBack) }) { padding ->
        Column(Modifier.padding(padding).verticalScroll(rememberScrollState()).padding(16.dp), verticalArrangement = Arrangement.spacedBy(16.dp)) {
            CardSection("Log a win") {
                Field(text, { text = it }, "What did you get done?", singleLine = false, minLines = 3)
                Field(tags, { tags = it }, "Tags, comma separated", capitalization = androidx.compose.ui.text.input.KeyboardCapitalization.None)
                Box {
                    OutlinedButton({ menu = true }, Modifier.fillMaxWidth()) { Text("Belongs to: ${chosen?.displayTitle ?: "General"}") }
                    DropdownMenu(menu, { menu = false }) {
                        DropdownMenuItem({ Text("General") }, { itemId = null; menu = false })
                        places.forEach { p -> DropdownMenuItem({ Text(p.displayTitle) }, { itemId = p.id; menu = false }) }
                    }
                }
                Row(Modifier.fillMaxWidth(), verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.SpaceBetween) {
                    VoiceButton(container, SpeechTarget.Bullets, journalContext, label = "Speak") { lines ->
                        val spoken = lines.joinToString("\n"); text = if (text.isEmpty()) spoken else "$text\n$spoken"
                    }
                    AiWriteMenu(container, WritingKind.Bullet, text, journalContext) { text = it }
                }
                PrimaryButton("Save", {
                    val list = text.lines().map { it.trim() }.filter { it.isNotEmpty() }
                    val tagList = tags.split(',').map { it.trim() }.filter { it.isNotEmpty() }
                    scope.launch { list.forEach { repo.save(Achievement(text = it, tags = tagList, itemID = itemId, sourceRaw = "journal")) } }
                    text = ""; tags = ""; saved = true
                }, enabled = text.isNotBlank())
                if (saved) Text("Saved to your profile", style = MaterialTheme.typography.labelLarge, color = MaterialTheme.colorScheme.primary)
                Text("Short and specific works best: what you did and the result, with numbers if you have them. We tidy what you say but never add facts.",
                    style = MaterialTheme.typography.bodySmall, color = MaterialTheme.colorScheme.onSurfaceVariant)
            }
            CardSection("Recent entries") {
                if (entries.isEmpty()) Text("Nothing yet.", color = MaterialTheme.colorScheme.onSurfaceVariant)
                entries.forEach { e ->
                    val place = items.firstOrNull { it.id == e.itemID }?.displayTitle ?: "General"
                    Row(Modifier.fillMaxWidth(), verticalAlignment = Alignment.Top) {
                        Column(Modifier.weight(1f)) {
                            Text(e.text)
                            Text("${formatDate(e.createdAt)}  •  $place" + if (e.tags.isNotEmpty()) "  •  ${e.tags.joinToString(", ")}" else "",
                                style = MaterialTheme.typography.bodySmall, color = MaterialTheme.colorScheme.onSurfaceVariant)
                        }
                        TextButton({ scope.launch { repo.deleteAchievement(e.id) } }) { Text("Delete") }
                    }
                }
            }
        }
    }
}
