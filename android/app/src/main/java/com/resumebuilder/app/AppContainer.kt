package com.resumebuilder.app

import android.content.Context
import com.resumebuilder.app.data.AppDatabase
import com.resumebuilder.app.data.Prefs
import com.resumebuilder.app.data.Repository

/** Holds the app-wide singletons. Later phases add the database, AI client, account and sync here. */
class AppContainer(val context: Context) {
    val prefs = Prefs(context)
    val database = AppDatabase.open(context)
    val repo = Repository(database.docs())
}
