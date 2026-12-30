package com.resumebuilder.app.ui.ai

import androidx.compose.ui.Alignment
import androidx.compose.material3.DropdownMenuItem
import androidx.compose.material3.DropdownMenu
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Box
import android.content.Intent
import android.net.Uri
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.FilterChip
import androidx.compose.material3.LinearProgressIndicator
import androidx.compose.material3.MaterialTheme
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
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.unit.dp
import com.resumebuilder.app.AppContainer
import com.resumebuilder.app.ai.CloudProvider
import com.resumebuilder.app.ui.components.CardSection
import com.resumebuilder.app.ui.components.Field
import com.resumebuilder.app.ui.components.ScreenBar
import com.resumebuilder.app.ui.components.SoftButton
import com.resumebuilder.app.ui.components.formatDateTime
import kotlinx.coroutines.launch

@Composable
fun AiSettingsScreen(container: AppContainer, onBack: () -> Unit) {
    val ai = container.ai
    val context = LocalContext.current
    val scope = rememberCoroutineScope()
    val usage by ai.usage.collectAsState()
    val selectable = CloudProvider.entries.filter { it != CloudProvider.Hosted || ai.isHostedConfigured }
    var provider by remember { mutableStateOf(ai.provider) }
    var key by remember(provider) { mutableStateOf(ai.key(provider)) }
    var model by remember(provider) { mutableStateOf(ai.model(provider)) }
    var testResult by remember { mutableStateOf<String?>(null) }
    var testing by remember { mutableStateOf(false) }

    LaunchedEffect(Unit) { ai.refreshUsage() }

    Scaffold(containerColor = MaterialTheme.colorScheme.background, topBar = { ScreenBar("AI settings", onBack) }) { padding ->
        Column(Modifier.padding(padding).verticalScroll(rememberScrollState()).padding(16.dp), verticalArrangement = Arrangement.spacedBy(16.dp)) {
            CardSection("Your AI use", outside = true) {
                Row(Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.SpaceBetween) { Text("Today on this phone"); Text(ai.todayCount.toString(), color = MaterialTheme.colorScheme.onSurfaceVariant) }
                Row(Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.SpaceBetween) { Text("All time"); Text(ai.lifetime.toString(), color = MaterialTheme.colorScheme.onSurfaceVariant) }
                usage?.let { u ->
                    Text("Free cloud AI today: ${u.remaining} of ${u.limit} left", style = MaterialTheme.typography.titleSmall)
                    LinearProgressIndicator(progress = { u.fractionUsed.toFloat() }, Modifier.fillMaxWidth())
                    Text("Resets ${formatDateTime(u.resetsAt)}", style = MaterialTheme.typography.bodySmall, color = MaterialTheme.colorScheme.onSurfaceVariant)
                }
                Text("Counts stay on this phone. The free cloud allowance is shared fairly: each phone gets a daily amount, and a request that gets no answer isn't counted.",
                    style = MaterialTheme.typography.bodySmall, color = MaterialTheme.colorScheme.onSurfaceVariant)
            }
            CardSection("Free cloud AI", outside = true) {
                var pMenu by remember { mutableStateOf(false) }
                Box {
                    Row(Modifier.fillMaxWidth().clickable { pMenu = true }.padding(vertical = 6.dp), horizontalArrangement = Arrangement.SpaceBetween,
                        verticalAlignment = Alignment.CenterVertically) {
                        Text("Provider")
                        Text(provider.title + "  ⌄", color = MaterialTheme.colorScheme.primary)
                    }
                    DropdownMenu(pMenu, { pMenu = false }, shape = androidx.compose.foundation.shape.RoundedCornerShape(22.dp)) {
                        selectable.forEach { p ->
                            DropdownMenuItem(text = { Text(p.title) }, onClick = { provider = p; ai.provider = p; testResult = null; pMenu = false })
                        }
                    }
                }
                if (provider.usesKey) {
                    Field(key, { key = it; ai.setKey(provider, it) }, "API key", capitalization = androidx.compose.ui.text.input.KeyboardCapitalization.None)
                    Field(model, { model = it; ai.setModel(provider, it) }, "Model", capitalization = androidx.compose.ui.text.input.KeyboardCapitalization.None)
                    TextButton({ context.startActivity(Intent(Intent.ACTION_VIEW, Uri.parse(provider.keyPage)).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)) }) {
                        Text("Get a free key from ${provider.title}")
                    }
                } else {
                    Text("No key needed. Free daily limits apply.", style = MaterialTheme.typography.bodySmall)
                }
                SoftButton(if (testing) "Testing…" else "Test connection", {
                    testing = true; testResult = null
                    scope.launch { testResult = ai.test(); testing = false }
                }, enabled = !testing && ai.isConfigured)
                testResult?.let { Text(it, style = MaterialTheme.typography.bodySmall) }
            }
            CardSection("Privacy", outside = true) {
                Text("Cloud AI sends the text you are working on, such as a bullet, your summary or resume details for a cover letter, to the provider you pick. With your own key, the key is stored encrypted on this phone. With the hosted option, the app's server forwards your text to its AI provider and keeps only anonymous usage counts, not your text. The app sends nothing to the cloud unless you use an AI feature. Free tiers can use your text to improve their models, so check the provider's terms.",
                    style = MaterialTheme.typography.bodySmall, color = MaterialTheme.colorScheme.onSurfaceVariant)
            }
        }
    }
}
