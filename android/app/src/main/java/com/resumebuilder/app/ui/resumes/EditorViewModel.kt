package com.resumebuilder.app.ui.resumes

import androidx.lifecycle.ViewModel
import androidx.lifecycle.ViewModelProvider
import androidx.lifecycle.viewModelScope
import com.resumebuilder.app.AppContainer
import com.resumebuilder.app.data.Resume
import kotlinx.coroutines.Job
import kotlinx.coroutines.delay
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.launch
import java.util.UUID

/** Holds the resume being edited and saves it shortly after each change. */
class EditorViewModel(private val container: AppContainer, val id: UUID) : ViewModel() {
    private val _resume = MutableStateFlow<Resume?>(null)
    val resume: StateFlow<Resume?> = _resume
    private val _missing = MutableStateFlow(false)
    val missing: StateFlow<Boolean> = _missing
    private var saveJob: Job? = null
    private var dirty = false

    init {
        viewModelScope.launch {
            val r = container.repo.getResume(id)
            if (r == null) _missing.value = true else _resume.value = r
        }
    }

    /** Applies a change. Pass touch = false for changes that shouldn't count as an edit. */
    fun update(touch: Boolean = true, change: (Resume) -> Resume) {
        val cur = _resume.value ?: return
        val next = change(cur).let { if (touch) it.touched() else it }
        if (next == cur) return
        _resume.value = next
        dirty = true
        saveJob?.cancel()
        saveJob = viewModelScope.launch { delay(400); flush() }
    }

    private suspend fun flush() {
        val r = _resume.value ?: return
        if (!dirty) return
        dirty = false
        container.repo.save(r)
    }

    override fun onCleared() {
        val r = _resume.value
        if (dirty && r != null) {
            dirty = false
            container.appScope.launch { container.repo.save(r) }
        }
    }

    class Factory(private val container: AppContainer, private val id: UUID) : ViewModelProvider.Factory {
        @Suppress("UNCHECKED_CAST")
        override fun <T : ViewModel> create(modelClass: Class<T>): T = EditorViewModel(container, id) as T
    }
}
