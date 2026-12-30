package com.resumebuilder.app

import android.content.Context
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.SupervisorJob
import com.resumebuilder.app.data.AppDatabase
import com.resumebuilder.app.account.AccountStore
import com.resumebuilder.app.ai.AiClient
import com.resumebuilder.app.sync.SyncEngine
import com.resumebuilder.app.data.Prefs
import com.resumebuilder.app.data.SecureStore
import com.resumebuilder.app.data.Repository

/** Holds the app-wide singletons. Later phases add the database, AI client, account and sync here. */
class AppContainer(val context: Context) {
    /** For work that must finish even if a screen closes, like saving the last edit. */
    val appScope = CoroutineScope(SupervisorJob() + Dispatchers.IO)

    val prefs = Prefs(context)
    val database = AppDatabase.open(context)
    val repo = Repository(database.docs())
    val secure = SecureStore(context)

    /** Signed-in users get a larger daily AI allowance, so AI calls use the account token when there is one. */
    val ai: AiClient = AiClient(prefs, secure) { account.accessToken() }
    val account: AccountStore = AccountStore(secure, ai) { userId -> sync.forget(userId) }
    val sync: SyncEngine = SyncEngine(repo, account, prefs)
}
