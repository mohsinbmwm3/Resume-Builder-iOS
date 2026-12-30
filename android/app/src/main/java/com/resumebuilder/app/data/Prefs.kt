package com.resumebuilder.app.data

import android.content.Context
import androidx.core.content.edit
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.StateFlow

enum class AppearanceMode(val raw: String, val label: String) {
    System("system", "System"), Light("light", "Light"), Dark("dark", "Dark");

    companion object {
        fun from(raw: String?) = entries.firstOrNull { it.raw == raw } ?: System
    }
}

/** Small key-value settings. Not for secrets: those go in [SecureStore]. */
class Prefs(context: Context) {
    private val sp = context.getSharedPreferences("settings", Context.MODE_PRIVATE)

    private val _appearance = MutableStateFlow(AppearanceMode.from(sp.getString("appearanceMode", null)))
    val appearance: StateFlow<AppearanceMode> = _appearance

    fun setAppearance(mode: AppearanceMode) {
        sp.edit { putString("appearanceMode", mode.raw) }
        _appearance.value = mode
    }

    private val _tourDone = MutableStateFlow(sp.getBoolean("onboarding.completed", false))
    val tourDone: StateFlow<Boolean> = _tourDone

    fun setTourDone(done: Boolean) {
        sp.edit { putBoolean("onboarding.completed", done) }
        _tourDone.value = done
    }

    fun getString(key: String, default: String = ""): String = sp.getString(key, default) ?: default
    fun putString(key: String, value: String) = sp.edit { putString(key, value) }
    fun getLong(key: String, default: Long = 0L): Long = sp.getLong(key, default)
    fun putLong(key: String, value: Long) = sp.edit { putLong(key, value) }
    fun getInt(key: String, default: Int = 0): Int = sp.getInt(key, default)
    fun putInt(key: String, value: Int) = sp.edit { putInt(key, value) }
    fun getBoolean(key: String, default: Boolean = false): Boolean = sp.getBoolean(key, default)
    fun putBoolean(key: String, value: Boolean) = sp.edit { putBoolean(key, value) }
    fun remove(key: String) = sp.edit { remove(key) }
}
