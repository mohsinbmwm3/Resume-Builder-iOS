package com.resumebuilder.app.ui.settings

import android.app.Activity
import android.content.Context
import android.content.Intent
import android.net.Uri
import android.os.Build
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.AlertDialog
import androidx.compose.material3.FilterChip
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
import com.google.android.play.core.review.ReviewManagerFactory
import com.resumebuilder.app.AppContainer
import com.resumebuilder.app.BuildConfig
import com.resumebuilder.app.data.AppearanceMode
import com.resumebuilder.app.data.Collection
import com.resumebuilder.app.ui.components.CardSection
import com.resumebuilder.app.ui.components.ScreenBar
import com.resumebuilder.app.ui.components.SoftButton
import kotlinx.coroutines.launch

/** Opens the mail app with the device and app details filled in, so a bug report is useful. */
fun sendFeedback(context: Context) {
    val body = "\n\n—\nResume Builder ${BuildConfig.VERSION_NAME} (${BuildConfig.VERSION_CODE})\n" +
        "Android ${Build.VERSION.RELEASE}, ${Build.MANUFACTURER} ${Build.MODEL}"
    val intent = Intent(Intent.ACTION_SENDTO).apply {
        data = Uri.parse("mailto:")
        if (BuildConfig.SUPPORT_EMAIL.isNotBlank()) putExtra(Intent.EXTRA_EMAIL, arrayOf(BuildConfig.SUPPORT_EMAIL))
        putExtra(Intent.EXTRA_SUBJECT, "Resume Builder feedback")
        putExtra(Intent.EXTRA_TEXT, body)
    }
    runCatching { context.startActivity(Intent.createChooser(intent, "Send feedback").addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)) }
}

/** Asks Google Play to show its review sheet. Play decides whether to show it, so this may do nothing. */
fun requestReview(activity: Activity) {
    val manager = ReviewManagerFactory.create(activity)
    manager.requestReviewFlow().addOnSuccessListener { info -> manager.launchReviewFlow(activity, info) }
}

private fun Context.activity(): Activity? {
    var c = this
    while (c is android.content.ContextWrapper) { if (c is Activity) return c; c = c.baseContext }
    return null
}

/** Asks for a review once, after the person has made two or more resumes and used the app on a few days. */
object ReviewPrompt {
    private const val KEY_ASKED = "review.askedAt"
    private const val KEY_LAUNCHES = "review.launches"

    fun noteLaunch(container: AppContainer) {
        container.prefs.putInt(KEY_LAUNCHES, container.prefs.getInt(KEY_LAUNCHES) + 1)
    }

    suspend fun maybeAsk(container: AppContainer, context: Context) {
        val prefs = container.prefs
        if (prefs.getLong(KEY_ASKED) != 0L) return
        if (prefs.getInt(KEY_LAUNCHES) < 4) return
        if (container.repo.count(Collection.Resume) < 2) return
        val activity = context.activity() ?: return
        prefs.putLong(KEY_ASKED, System.currentTimeMillis())
        requestReview(activity)
    }
}

@Composable
fun SettingsScreen(container: AppContainer, onOpenAi: () -> Unit, onOpenAccount: () -> Unit, onShowTour: () -> Unit, onBack: () -> Unit) {
    val context = LocalContext.current
    val mode by container.prefs.appearance.collectAsState()
    var counts by remember { mutableStateOf<Map<Collection, Int>>(emptyMap()) }
    var confirmClear by remember { mutableStateOf(false) }
    var refresh by remember { mutableStateOf(0) }
    val scope = rememberCoroutineScope()

    LaunchedEffect(refresh) { counts = Collection.entries.associateWith { container.repo.count(it) } }

    Scaffold(containerColor = MaterialTheme.colorScheme.background, topBar = { ScreenBar("Settings", onBack) }) { padding ->
        Column(Modifier.padding(padding).verticalScroll(rememberScrollState()).padding(16.dp), verticalArrangement = Arrangement.spacedBy(16.dp)) {
            CardSection("Appearance", outside = true) {
                Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                    AppearanceMode.entries.forEach { m ->
                        FilterChip(mode == m, { container.prefs.setAppearance(m) }, label = { Text(m.label) })
                    }
                }
            }
            CardSection("Account and AI", outside = true) {
                SoftButton("Account and sync", onOpenAccount, Modifier.fillMaxWidth())
                SoftButton("AI settings", onOpenAi, Modifier.fillMaxWidth())
            }
            CardSection("Storage on this phone", outside = true) {
                StorageRow("Resumes", counts[Collection.Resume])
                StorageRow("Cover letters", counts[Collection.CoverLetter])
                StorageRow("Job applications", counts[Collection.Application])
                StorageRow("Career items", counts[Collection.CareerItem])
                StorageRow("Achievements", counts[Collection.Achievement])
                StorageRow("Skills", counts[Collection.CareerSkill])
                Text("Everything is stored on this phone. Sign in and tap sync to copy it to your other devices.",
                    style = MaterialTheme.typography.bodySmall, color = MaterialTheme.colorScheme.onSurfaceVariant)
                SoftButton("Delete all data on this phone…", { confirmClear = true }, Modifier.fillMaxWidth())
            }
            CardSection("Help", outside = true) {
                SoftButton("Welcome tour", onShowTour, Modifier.fillMaxWidth())
                SoftButton("Send feedback", { sendFeedback(context) }, Modifier.fillMaxWidth())
                SoftButton("Rate the app", { context.activity()?.let(::requestReview) }, Modifier.fillMaxWidth())
            }
            Text("Resume Builder ${BuildConfig.VERSION_NAME}", style = MaterialTheme.typography.bodySmall,
                color = MaterialTheme.colorScheme.onSurfaceVariant, modifier = Modifier.padding(horizontal = 4.dp))
        }
    }

    if (confirmClear) {
        AlertDialog(
            onDismissRequest = { confirmClear = false },
            title = { Text("Delete all data on this phone?") },
            text = { Text("This removes every resume, cover letter, application and career item stored here. Anything already synced stays in your account. This can't be undone.") },
            confirmButton = {
                TextButton({
                    confirmClear = false
                    scope.launch {
                        container.repo.clearAll()
                        // Reset the sync ledger too, so the next sync restores from the account instead of treating this as deletes.
                        container.account.user.value?.let { container.sync.forget(it.id) }
                        refresh++
                    }
                }) { Text("Delete everything") }
            },
            dismissButton = { TextButton({ confirmClear = false }) { Text("Cancel") } }
        )
    }
}

@Composable
private fun StorageRow(title: String, count: Int?) {
    Row(Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.SpaceBetween) {
        Text(title)
        Text(count?.toString() ?: "–", color = MaterialTheme.colorScheme.onSurfaceVariant)
    }
}
