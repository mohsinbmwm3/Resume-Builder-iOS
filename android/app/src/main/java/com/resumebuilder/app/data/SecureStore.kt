package com.resumebuilder.app.data

import android.content.Context
import android.content.SharedPreferences
import androidx.core.content.edit
import androidx.security.crypto.EncryptedSharedPreferences
import androidx.security.crypto.MasterKey

/** Keeps secrets (API keys, tokens) encrypted with a key held in the Android Keystore. */
class SecureStore(context: Context) {
    private val memory = HashMap<String, String>()
    private val prefs: SharedPreferences? = try {
        val key = MasterKey.Builder(context).setKeyScheme(MasterKey.KeyScheme.AES256_GCM).build()
        EncryptedSharedPreferences.create(context, "secure", key,
            EncryptedSharedPreferences.PrefKeyEncryptionScheme.AES256_SIV,
            EncryptedSharedPreferences.PrefValueEncryptionScheme.AES256_GCM)
    } catch (e: Exception) {
        null   // If the keystore is unavailable, secrets live in memory for this session only. Nothing is written in plain text.
    }

    fun read(name: String): String? = prefs?.getString(name, null) ?: memory[name]

    fun write(name: String, value: String) {
        if (value.isEmpty()) { remove(name); return }
        if (prefs != null) prefs.edit { putString(name, value) } else memory[name] = value
    }

    fun remove(name: String) {
        prefs?.edit { remove(name) }
        memory.remove(name)
    }
}
