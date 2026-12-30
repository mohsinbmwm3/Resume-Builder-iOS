package com.resumebuilder.app.ui.account

import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.offset
import androidx.compose.foundation.background
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.CheckCircle
import androidx.compose.material.icons.filled.Cloud
import androidx.compose.material.icons.filled.CloudOff
import androidx.compose.material.icons.outlined.Cloud
import androidx.compose.material3.CircularProgressIndicator
import androidx.compose.material3.ExperimentalMaterial3Api
import androidx.compose.material3.Icon
import androidx.compose.material3.IconButton
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.pulltorefresh.PullToRefreshBox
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
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.unit.dp
import com.resumebuilder.app.AppContainer
import com.resumebuilder.app.sync.SyncEngine
import kotlinx.coroutines.delay
import kotlinx.coroutines.launch

/** The sync button in every tab's top bar. A dot means there are changes waiting. Shown only when signed in. */
@Composable
fun SyncToolbar(container: AppContainer, onOpenAccount: () -> Unit) {
    val user by container.account.user.collectAsState()
    val status by container.sync.status.collectAsState()
    val pending by container.sync.pending.collectAsState()
    val scope = rememberCoroutineScope()
    var justFinished by remember { mutableStateOf(false) }

    LaunchedEffect(user?.id) { container.sync.refreshStatus() }
    LaunchedEffect(status) {
        if (status is SyncEngine.Status.Idle && container.sync.lastSync.value > 0 && System.currentTimeMillis() - container.sync.lastSync.value < 2000) {
            justFinished = true; delay(1500); justFinished = false
        }
    }
    if (user == null) return

    IconButton({ scope.launch { container.sync.syncNow() } }) {
        Box(contentAlignment = Alignment.Center) {
            when {
                status is SyncEngine.Status.Syncing -> CircularProgressIndicator(Modifier.size(22.dp), strokeWidth = 2.dp)
                status is SyncEngine.Status.Failed -> Icon(Icons.Default.CloudOff, "Sync failed. Tap to try again.", tint = MaterialTheme.colorScheme.error)
                justFinished -> Icon(Icons.Default.CheckCircle, "Synced", tint = Color(0xFF34C759))
                else -> Icon(Icons.Outlined.Cloud, if (pending > 0) "Sync now. $pending changes waiting." else "Sync now")
            }
            if (pending > 0 && status is SyncEngine.Status.Idle && !justFinished) {
                Box(Modifier.align(Alignment.TopEnd).offset(x = 2.dp, y = (-2).dp).size(9.dp).clip(CircleShape).background(MaterialTheme.colorScheme.primary))
            }
        }
    }
}

/** Pull down to sync with your other devices. Does nothing when signed out. */
@OptIn(ExperimentalMaterial3Api::class)
@Composable
fun SyncRefreshBox(container: AppContainer, modifier: Modifier = Modifier, content: @Composable () -> Unit) {
    val user by container.account.user.collectAsState()
    val status by container.sync.status.collectAsState()
    val scope = rememberCoroutineScope()
    if (user == null) { Box(modifier) { content() }; return }
    PullToRefreshBox(
        isRefreshing = status is SyncEngine.Status.Syncing,
        onRefresh = { scope.launch { container.sync.syncNow() } },
        modifier = modifier
    ) { content() }
}

