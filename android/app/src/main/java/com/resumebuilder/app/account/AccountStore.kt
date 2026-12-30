package com.resumebuilder.app.account

import android.app.Activity
import androidx.credentials.CredentialManager
import androidx.credentials.CustomCredential
import androidx.credentials.GetCredentialRequest
import androidx.credentials.exceptions.GetCredentialCancellationException
import androidx.credentials.exceptions.GetCredentialException
import com.google.android.libraries.identity.googleid.GetSignInWithGoogleOption
import com.google.android.libraries.identity.googleid.GoogleIdTokenCredential
import com.resumebuilder.app.BuildConfig
import com.resumebuilder.app.ai.AiClient
import com.resumebuilder.app.data.SecureStore
import com.resumebuilder.app.net.Http
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.sync.Mutex
import kotlinx.coroutines.sync.withLock
import kotlinx.serialization.json.Json
import kotlinx.serialization.json.buildJsonObject
import kotlinx.serialization.json.contentOrNull
import kotlinx.serialization.json.doubleOrNull
import kotlinx.serialization.json.intOrNull
import kotlinx.serialization.json.jsonObject
import kotlinx.serialization.json.jsonPrimitive
import kotlinx.serialization.json.put
import java.io.IOException
import java.security.SecureRandom
import java.util.Base64

class AccountException(message: String) : Exception(message)

data class User(val id: String, val email: String, val name: String) {
    val displayName get() = name.ifEmpty { email.ifEmpty { "Your account" } }
    val initials get() = displayName.split(' ').filter { it.isNotEmpty() }.take(2).joinToString("") { it.take(1) }.uppercase()
}

data class AccountUsage(val used: Int, val limit: Int, val lifetime: Int)

/** The signed-in account: tokens kept encrypted, refreshed when needed, and the calls to our backend. Signing in is optional. */
class AccountStore(private val secure: SecureStore, private val ai: AiClient, private val onForget: (String) -> Unit = {}) {
    private val _user = MutableStateFlow<User?>(load())
    val user: StateFlow<User?> = _user
    private val _usage = MutableStateFlow<AccountUsage?>(null)
    val usage: StateFlow<AccountUsage?> = _usage
    private val _working = MutableStateFlow(false)
    val working: StateFlow<Boolean> = _working
    private val _error = MutableStateFlow<String?>(null)
    val error: StateFlow<String?> = _error
    private val refreshLock = Mutex()

    val isSignedIn get() = _user.value != null
    val canSignIn get() = ai.isHostedConfigured && BuildConfig.GOOGLE_WEB_CLIENT_ID.endsWith(".apps.googleusercontent.com")
    fun clearError() { _error.value = null }

    private object K { const val access = "account.access"; const val refresh = "account.refresh"; const val expiry = "account.expiry"; const val user = "account.user" }

    private fun load(): User? {
        val json = secure.read(K.user) ?: return null
        if (secure.read(K.refresh) == null) return null
        return runCatching {
            val o = Json.parseToJsonElement(json).jsonObject
            User(o["id"]!!.jsonPrimitive.content, o["email"]?.jsonPrimitive?.contentOrNull.orEmpty(), o["name"]?.jsonPrimitive?.contentOrNull.orEmpty())
        }.getOrNull()
    }

    // MARK: Sign in and out

    private fun random(n: Int): String {
        val b = ByteArray(n); SecureRandom().nextBytes(b)
        return Base64.getUrlEncoder().withoutPadding().encodeToString(b)
    }

    /** Asks Google for an ID token with Credential Manager, then trades it for our own session. */
    suspend fun signInWithGoogle(activity: Activity) {
        if (_working.value) return
        _error.value = null
        _working.value = true
        try {
            if (!canSignIn) throw AccountException("Google sign-in isn't set up in this build.")
            val nonce = random(24)
            val option = GetSignInWithGoogleOption.Builder(BuildConfig.GOOGLE_WEB_CLIENT_ID).setNonce(nonce).build()
            val request = GetCredentialRequest.Builder().addCredentialOption(option).build()
            val credential = try {
                CredentialManager.create(activity).getCredential(activity, request).credential
            } catch (e: GetCredentialCancellationException) { return }
            catch (e: GetCredentialException) { throw AccountException("Google sign-in didn't finish. ${e.message.orEmpty()}") }
            if (credential !is CustomCredential || credential.type != GoogleIdTokenCredential.TYPE_GOOGLE_ID_TOKEN_CREDENTIAL)
                throw AccountException("Google sign-in returned something unexpected.")
            val idToken = GoogleIdTokenCredential.createFrom(credential.data).idToken
            val r = send("POST", "v1/auth/google", buildJsonObject { put("idToken", idToken); put("nonce", nonce) }.toString(), null)
            val session = Session.parse(r.body)
            if (r.status != 200 || session == null) throw AccountException(serverMessage(r.body, r.status))
            store(session)
            refreshProfile()
        } catch (e: AccountException) { _error.value = e.message }
        finally { _working.value = false }
    }

    suspend fun signOut() {
        secure.read(K.refresh)?.let { refresh ->
            runCatching { send("POST", "v1/auth/logout", buildJsonObject { put("refreshToken", refresh) }.toString(), null) }
        }
        clearLocal()
    }

    /** Deletes the account and everything stored for it on our server. Data on this device stays. */
    suspend fun deleteAccount(): Boolean {
        _working.value = true
        return try {
            val r = authorized("DELETE", "v1/account")
            if (r.status != 200) throw AccountException(serverMessage(r.body, r.status))
            _user.value?.id?.let(onForget)
            clearLocal()
            true
        } catch (e: AccountException) { _error.value = e.message; false }
        finally { _working.value = false }
    }

    suspend fun refreshProfile() {
        if (!isSignedIn) return
        val r = runCatching { authorized("GET", "v1/me") }.getOrNull() ?: return
        if (r.status != 200) return
        val u = runCatching { Json.parseToJsonElement(r.body).jsonObject["usage"]?.jsonObject }.getOrNull() ?: return
        _usage.value = AccountUsage(u["used"]?.jsonPrimitive?.intOrNull ?: 0, u["limit"]?.jsonPrimitive?.intOrNull ?: 0, u["lifetime"]?.jsonPrimitive?.intOrNull ?: 0)
    }

    // MARK: Tokens

    /** A token that is valid now, refreshed first if it's about to expire. Null when signed out. */
    suspend fun accessToken(): String? {
        if (!isSignedIn) return null
        val expiry = secure.read(K.expiry)?.toDoubleOrNull() ?: 0.0
        secure.read(K.access)?.let { if (expiry - 60 > System.currentTimeMillis() / 1000.0) return it }
        return if (refresh()) secure.read(K.access) else null
    }

    /** One refresh at a time, even if several requests notice the expiry together. */
    private suspend fun refresh(): Boolean = refreshLock.withLock {
        val refresh = secure.read(K.refresh) ?: return false
        try {
            val r = send("POST", "v1/auth/refresh", buildJsonObject { put("refreshToken", refresh) }.toString(), null)
            val session = Session.parse(r.body)
            if (r.status == 200 && session != null) { store(session); return true }
            // The server rejected it (revoked, expired or account deleted): sign out here too.
            if (r.status == 401) clearLocal()
        } catch (e: AccountException) { /* offline: keep the session and try again later */ }
        false
    }

    class Reply(val status: Int, val body: String)

    /** An authorized call. If the server says the token is stale, refreshes once and retries. */
    suspend fun authorized(method: String, path: String, body: String? = null): Reply {
        val token = accessToken()
            ?: throw AccountException(if (isSignedIn) "Couldn't reach the server. Check your connection." else "You're signed out.")
        var r = send(method, path, body, token)
        if (r.status == 401 && refresh()) secure.read(K.access)?.let { r = send(method, path, body, it) }
        return r
    }

    // MARK: Plumbing

    private class Session(val access: String, val refresh: String, val expiresIn: Double, val user: User) {
        companion object {
            fun parse(body: String): Session? = runCatching {
                val o = Json.parseToJsonElement(body).jsonObject
                val u = o["user"]!!.jsonObject
                Session(o["accessToken"]!!.jsonPrimitive.content, o["refreshToken"]!!.jsonPrimitive.content,
                    o["expiresIn"]?.jsonPrimitive?.doubleOrNull ?: 3600.0,
                    User(u["id"]!!.jsonPrimitive.content, u["email"]?.jsonPrimitive?.contentOrNull.orEmpty(), u["name"]?.jsonPrimitive?.contentOrNull.orEmpty()))
            }.getOrNull()
        }
    }

    private fun store(s: Session) {
        secure.write(K.access, s.access)
        secure.write(K.refresh, s.refresh)
        secure.write(K.expiry, (System.currentTimeMillis() / 1000.0 + s.expiresIn).toString())
        secure.write(K.user, buildJsonObject { put("id", s.user.id); put("email", s.user.email); put("name", s.user.name) }.toString())
        _user.value = s.user
    }

    private fun clearLocal() {
        listOf(K.access, K.refresh, K.expiry, K.user).forEach(secure::remove)
        _user.value = null
        _usage.value = null
    }

    private suspend fun send(method: String, path: String, body: String?, token: String? = null): Reply {
        val base = ai.baseUrl ?: throw AccountException("The server address isn't set in this build.")
        return try {
            val r = Http.send("$base/$path", body, token, method = if (method == "GET" && body == null) "GET" else method)
            Reply(r.status, r.body)
        } catch (e: IOException) {
            throw AccountException("Couldn't reach the server. Check your connection.")
        }
    }

    private fun serverMessage(body: String, status: Int): String {
        val text = runCatching { Json.parseToJsonElement(body).jsonObject["error"]?.jsonPrimitive?.contentOrNull }.getOrNull()
        return if (!text.isNullOrEmpty()) text else "Something went wrong ($status). Please try again."
    }

}
