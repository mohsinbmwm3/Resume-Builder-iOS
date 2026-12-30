package com.resumebuilder.app.ui.ai

import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.AutoAwesome
import androidx.compose.material3.AlertDialog
import androidx.compose.material3.CircularProgressIndicator
import androidx.compose.material3.DropdownMenu
import androidx.compose.material3.DropdownMenuItem
import androidx.compose.material3.Icon
import androidx.compose.material3.IconButton
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Modifier
import androidx.compose.ui.unit.dp
import com.resumebuilder.app.AppContainer
import com.resumebuilder.app.ai.AiException
import com.resumebuilder.app.ai.AiInput
import com.resumebuilder.app.ai.AiTask

enum class WritingKind { Summary, Bullet, Headline }

class WritingAction(val title: String, val task: AiTask)

private fun actionsFor(kind: WritingKind, hasText: Boolean): List<WritingAction> = when (kind) {
    WritingKind.Summary ->
        (if (hasText) listOf(WritingAction("Improve wording", AiTask.Improve), WritingAction("Make it shorter", AiTask.Shorter),
            WritingAction("Fix spelling and grammar", AiTask.FixGrammar), WritingAction("Expand", AiTask.Expand)) else emptyList()) +
            WritingAction(if (hasText) "Write a new summary" else "Write a summary from my resume", AiTask.Summary)
    WritingKind.Bullet ->
        if (hasText) listOf(WritingAction("Improve wording", AiTask.Improve), WritingAction("Show more impact", AiTask.Impact),
            WritingAction("Make it shorter", AiTask.Shorter), WritingAction("Fix spelling and grammar", AiTask.FixGrammar))
        else emptyList()
    WritingKind.Headline -> listOf(WritingAction(if (hasText) "Suggest a better headline" else "Suggest a headline", AiTask.Headline))
}

/**
 * A sparkles button that offers writing help for one text field. The result is always shown first,
 * so nothing is overwritten without a tap.
 */
@Composable
fun AiWriteMenu(container: AppContainer, kind: WritingKind, text: String, context: () -> String, onOpenSettings: () -> Unit = {}, onUse: (String) -> Unit) {
    var menu by remember { mutableStateOf(false) }
    var job by remember { mutableStateOf<WritingAction?>(null) }
    var attempt by remember { mutableIntStateOf(0) }
    var notSetUp by remember { mutableStateOf(false) }
    var original by remember { mutableStateOf("") }
    var ctxText by remember { mutableStateOf("") }
    val actions = actionsFor(kind, text.isNotBlank())

    androidx.compose.foundation.layout.Box {
        IconButton({ menu = true }) { Icon(Icons.Default.AutoAwesome, "Writing help", tint = MaterialTheme.colorScheme.primary) }
        DropdownMenu(menu, { menu = false }) {
            if (actions.isEmpty()) DropdownMenuItem({ Text("Write some text first") }, { menu = false })
            actions.forEach { a ->
                DropdownMenuItem({ Text(a.title) }, {
                    menu = false
                    if (!container.ai.isConfigured) { notSetUp = true } else { original = text; ctxText = context(); attempt = 0; job = a }
                })
            }
        }
    }

    job?.let { a ->
        SuggestionDialog(container, a, original, ctxText, attempt, onRetry = { attempt++ }, onUse = { onUse(it); job = null }, onClose = { job = null })
    }
    if (notSetUp) {
        AlertDialog(onDismissRequest = { notSetUp = false }, title = { Text("AI isn't set up") },
            text = { Text("Writing help needs the free cloud AI. Turn it on in AI settings.") },
            confirmButton = { TextButton({ notSetUp = false; onOpenSettings() }) { Text("AI settings") } },
            dismissButton = { TextButton({ notSetUp = false }) { Text("OK") } })
    }
}

@Composable
private fun SuggestionDialog(container: AppContainer, action: WritingAction, original: String, context: String, attempt: Int,
                             onRetry: () -> Unit, onUse: (String) -> Unit, onClose: () -> Unit) {
    var result by remember(action, attempt) { mutableStateOf<String?>(null) }
    var error by remember(action, attempt) { mutableStateOf<String?>(null) }
    LaunchedEffect(action, attempt) {
        try {
            result = container.ai.run(action.task, AiInput(text = original, context = context)).text.trim()
        } catch (e: AiException) { error = e.message }
        catch (e: Exception) { error = "Something went wrong. Try again." }
    }
    AlertDialog(
        onDismissRequest = onClose,
        title = { Text(action.title) },
        text = {
            Column(verticalArrangement = Arrangement.spacedBy(12.dp)) {
                when {
                    error != null -> Text(error!!, color = MaterialTheme.colorScheme.error)
                    result == null -> Row(horizontalArrangement = Arrangement.spacedBy(12.dp)) { CircularProgressIndicator(Modifier.padding(2.dp), strokeWidth = 2.dp); Text("Writing…") }
                    else -> {
                        if (original.isNotBlank()) {
                            Text("Original", style = MaterialTheme.typography.labelMedium, color = MaterialTheme.colorScheme.onSurfaceVariant)
                            Text(original, style = MaterialTheme.typography.bodyMedium)
                        }
                        Text("Suggestion", style = MaterialTheme.typography.labelMedium, color = MaterialTheme.colorScheme.primary)
                        Text(result!!, style = MaterialTheme.typography.bodyMedium)
                        Text("Check the result for accuracy before you use it. Placeholders like [X%] need your real numbers.",
                            style = MaterialTheme.typography.bodySmall, color = MaterialTheme.colorScheme.onSurfaceVariant)
                    }
                }
            }
        },
        confirmButton = { if (result != null) TextButton({ onUse(result!!) }) { Text("Use") } },
        dismissButton = {
            Row {
                if (result != null || error != null) TextButton(onRetry) { Text("Try again") }
                TextButton(onClose) { Text("Cancel") }
            }
        }
    )
}

