package com.resumebuilder.app

import android.content.Context
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.SupervisorJob
import com.resumebuilder.app.data.AppDatabase
import com.resumebuilder.app.ai.AiClient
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

    /** Set by the account feature so AI calls and sync use the signed-in user's token. */
    @Volatile var accessTokenProvider: suspend () -> String? = { null }

    val ai = AiClient(prefs, secure) { accessTokenProvider() }
}
