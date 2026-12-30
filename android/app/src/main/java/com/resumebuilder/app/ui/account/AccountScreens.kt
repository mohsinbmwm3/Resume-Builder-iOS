package com.resumebuilder.app.ui.account

import androidx.compose.material.icons.filled.CheckCircle
import android.app.Activity
import androidx.compose.animation.core.LinearEasing
import androidx.compose.animation.core.RepeatMode
import androidx.compose.animation.core.animateFloat
import androidx.compose.animation.core.infiniteRepeatable
import androidx.compose.animation.core.rememberInfiniteTransition
import androidx.compose.animation.core.tween
import androidx.compose.foundation.Canvas
import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.verticalScroll
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.Close
import androidx.compose.material3.AlertDialog
import androidx.compose.material3.CircularProgressIndicator
import androidx.compose.material3.Icon
import androidx.compose.material3.IconButton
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
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.resumebuilder.app.AppContainer
import com.resumebuilder.app.sync.SyncEngine
import com.resumebuilder.app.ui.components.CardSection
import com.resumebuilder.app.ui.components.ScreenBar
import com.resumebuilder.app.ui.components.SoftButton
import kotlinx.coroutines.launch

/** A slow, soft color wash behind the sign-in page. */
@Composable
private fun Aurora(modifier: Modifier = Modifier) {
    val t by rememberInfiniteTransition(label = "aurora").animateFloat(0f, 1f, infiniteRepeatable(tween(14000, easing = LinearEasing), RepeatMode.Reverse), label = "t")
    Canvas(modifier.background(Color(0xFF0B1020))) {
        fun blob(color: Color, cx: Float, cy: Float, r: Float) =
            drawCircle(Brush.radialGradient(listOf(color.copy(alpha = 0.55f), Color.Transparent), Offset(cx, cy), r), r, Offset(cx, cy))
        blob(Color(0xFF4F46E5), size.width * (0.2f + 0.3f * t), size.height * (0.25f + 0.1f * t), size.width * 0.8f)
        blob(Color(0xFF06B6D4), size.width * (0.9f - 0.3f * t), size.height * (0.45f - 0.1f * t), size.width * 0.7f)
        blob(Color(0xFFDB2777), size.width * (0.4f + 0.2f * t), size.height * (0.85f - 0.15f * t), size.width * 0.75f)
    }
}

@Composable
fun SignInScreen(container: AppContainer, onClose: () -> Unit) {
    val account = container.account
    val user by account.user.collectAsState()
    val working by account.working.collectAsState()
    val error by account.error.collectAsState()
    val activity = LocalContext.current as Activity
    val scope = rememberCoroutineScope()
    LaunchedEffect(user) { if (user != null) onClose() }

    Box(Modifier.fillMaxSize()) {
        Aurora(Modifier.fillMaxSize())
        IconButton(onClose, Modifier.align(Alignment.TopEnd).padding(8.dp)) { Icon(Icons.Default.Close, "Close", tint = Color.White) }
        Column(Modifier.fillMaxSize().verticalScroll(rememberScrollState()).padding(28.dp), verticalArrangement = Arrangement.Center, horizontalAlignment = Alignment.CenterHorizontally) {
            Text("Your career, on every device", color = Color.White, fontSize = 30.sp, lineHeight = 36.sp, fontWeight = FontWeight.Bold, textAlign = TextAlign.Center)
            Text("Sign in to keep your profile and resumes safe, and get more free AI every day.", Modifier.padding(top = 12.dp), color = Color.White.copy(alpha = 0.85f), lineHeight = 22.sp, textAlign = TextAlign.Center)
            Text("Signing in is optional. Without an account, everything stays on this device.", Modifier.padding(top = 8.dp), color = Color.White.copy(alpha = 0.7f), fontSize = 13.sp, lineHeight = 18.sp, textAlign = TextAlign.Center)

            Column(Modifier.padding(top = 36.dp), horizontalAlignment = Alignment.CenterHorizontally, verticalArrangement = Arrangement.spacedBy(12.dp)) {
                if (account.canSignIn) {
                    Row(
                        Modifier.fillMaxWidth().clip(RoundedCornerShape(14.dp)).background(Color.White)
                            .clickable(enabled = !working) { scope.launch { account.signInWithGoogle(activity) } }.padding(vertical = 14.dp),
                        horizontalArrangement = Arrangement.Center, verticalAlignment = Alignment.CenterVertically
                    ) {
                        if (working) CircularProgressIndicator(Modifier.size(20.dp), strokeWidth = 2.dp, color = Color.Black)
                        else {
                            Text("G", color = Color(0xFF4285F4), fontWeight = FontWeight.Bold, fontSize = 20.sp)
                            Text("  Continue with Google", color = Color(0xFF1F1F1F), fontWeight = FontWeight.SemiBold)
                        }
                    }
                } else {
                    Text("Sign-in isn't set up in this build yet.", color = Color.White.copy(alpha = 0.85f), lineHeight = 22.sp, textAlign = TextAlign.Center)
                }
                error?.let { Text(it, color = Color(0xFFFFB4AB), textAlign = TextAlign.Center) }
                TextButton(onClose) { Text("Maybe later", color = Color.White) }
            }
        }
    }
}

@Composable
fun AccountScreen(container: AppContainer, onBack: () -> Unit) {
    val account = container.account
    val sync = container.sync
    val user by account.user.collectAsState()
    val usage by account.usage.collectAsState()
    val status by sync.status.collectAsState()
    val last by sync.lastSync.collectAsState()
    val pending by sync.pending.collectAsState()
    val note by sync.note.collectAsState()
    val working by account.working.collectAsState()
    val error by account.error.collectAsState()
    val scope = rememberCoroutineScope()
    var confirmDelete by remember { mutableStateOf(false) }
    var showSignIn by remember { mutableStateOf(false) }

    LaunchedEffect(user?.id) { account.refreshProfile(); sync.refreshStatus() }
    if (showSignIn) { SignInScreen(container) { showSignIn = false }; return }

    Scaffold(containerColor = MaterialTheme.colorScheme.background, topBar = { ScreenBar("Account", onBack) }) { padding ->
        Column(Modifier.padding(padding).verticalScroll(rememberScrollState()).padding(16.dp), verticalArrangement = Arrangement.spacedBy(16.dp)) {
            val u = user
            if (u == null) {
                CardSection("Not signed in", outside = true) {
                    Text("Sign in to keep your profile and resumes safe, sync them between your devices, and get more free AI every day. Everything keeps working without an account.",
                        style = MaterialTheme.typography.bodyMedium, color = MaterialTheme.colorScheme.onSurfaceVariant)
                    SoftButton("Sign in", { showSignIn = true }, Modifier.fillMaxWidth())
                }
                return@Column
            }
            CardSection("Signed in", outside = true) {
                Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(14.dp)) {
                    Box(Modifier.size(56.dp).clip(CircleShape).background(androidx.compose.ui.graphics.Brush.linearGradient(listOf(MaterialTheme.colorScheme.primary, Color(0xFF8B5CF6)))), contentAlignment = Alignment.Center) {
                        Text(u.initials, color = Color.White, fontWeight = FontWeight.Bold, fontSize = 20.sp)
                    }
                    Column { Text(u.displayName, style = MaterialTheme.typography.titleMedium); if (u.email.isNotEmpty() && u.email != u.displayName) Text(u.email, color = MaterialTheme.colorScheme.onSurfaceVariant) }
                }
                Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(6.dp)) {
                    Icon(androidx.compose.material.icons.Icons.Filled.CheckCircle, null, tint = Color(0xFF34C759), modifier = Modifier.size(18.dp))
                    Text("Signed in with Google", style = MaterialTheme.typography.bodyMedium, color = MaterialTheme.colorScheme.onSurfaceVariant)
                }
            }
            CardSection("Sync", outside = true) {
                if (last == 0L) Text("Your data isn't backed up yet. Tap Sync now to back it up and bring in anything from your other devices.", style = MaterialTheme.typography.bodyMedium)
                else Text("Last synced ${android.text.format.DateUtils.getRelativeTimeSpanString(last, System.currentTimeMillis(), android.text.format.DateUtils.MINUTE_IN_MILLIS)}")
                if (pending > 0) Text("Waiting to sync: $pending", color = MaterialTheme.colorScheme.onSurfaceVariant)
                (status as? SyncEngine.Status.Failed)?.let { Text(it.message, color = MaterialTheme.colorScheme.error) }
                note?.let { Text(it, style = MaterialTheme.typography.bodySmall, color = MaterialTheme.colorScheme.onSurfaceVariant) }
                SoftButton(if (status is SyncEngine.Status.Syncing) "Syncing…" else "Sync now", { scope.launch { sync.syncNow() } },
                    Modifier.fillMaxWidth(), enabled = status !is SyncEngine.Status.Syncing)
            }
            usage?.let { uu ->
                CardSection("AI usage", outside = true) {
                    Row(Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.SpaceBetween) { Text("Free AI today"); Text("${uu.used} of ${uu.limit}", color = MaterialTheme.colorScheme.onSurfaceVariant) }
                    if (uu.limit > 0) LinearProgressIndicator(progress = { (uu.used.toFloat() / uu.limit).coerceIn(0f, 1f) }, Modifier.fillMaxWidth())
                    Row(Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.SpaceBetween) { Text("All time"); Text("${uu.lifetime} ${if (uu.lifetime == 1) "use" else "uses"}", color = MaterialTheme.colorScheme.onSurfaceVariant) }
                    Text("Your daily allowance resets at midnight UTC.", style = MaterialTheme.typography.bodySmall, color = MaterialTheme.colorScheme.onSurfaceVariant)
                }
            }
            CardSection("Account", outside = true) {
                SoftButton("Sign out", { scope.launch { account.signOut() } }, Modifier.fillMaxWidth())
                TextButton({ confirmDelete = true }) { Text("Delete account…", color = MaterialTheme.colorScheme.error) }
                Text("Signing out keeps everything on this device. Deleting your account removes what we store on our server.",
                    style = MaterialTheme.typography.bodySmall, color = MaterialTheme.colorScheme.onSurfaceVariant)
                error?.let { Text(it, color = MaterialTheme.colorScheme.error) }
            }
        }
    }
    if (confirmDelete) {
        AlertDialog(
            onDismissRequest = { confirmDelete = false },
            title = { Text("Delete your account?") },
            text = { Text("This permanently removes your account and everything we store for it on our server. Resumes and your career profile on this device are not deleted. This can't be undone.") },
            confirmButton = { TextButton({ confirmDelete = false; scope.launch { account.deleteAccount() } }, enabled = !working) { Text("Delete account") } },
            dismissButton = { TextButton({ confirmDelete = false }) { Text("Cancel") } }
        )
    }
}
