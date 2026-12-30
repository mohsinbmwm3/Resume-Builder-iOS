package com.resumebuilder.app.ui.components

import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Job
import kotlinx.coroutines.delay
import kotlinx.coroutines.launch

/**
 * An edit buffer for one record. Typing updates [value] straight away (so fields never lag behind the
 * database) and the change is saved shortly after. Saving runs in the app scope so it finishes even if
 * the screen closes first.
 */
class Draft<T>(initial: T, private val scope: CoroutineScope, private val save: suspend (T) -> Unit) {
    var value by mutableStateOf(initial)
        private set
    private var job: Job? = null

    fun update(change: (T) -> T) {
        value = change(value)
        val snapshot = value
        job?.cancel()
        job = scope.launch { delay(350); save(snapshot) }
    }
}

@Composable
fun <T> rememberDraft(key: Any, initial: T, scope: CoroutineScope, save: suspend (T) -> Unit): Draft<T> =
    remember(key) { Draft(initial, scope, save) }
