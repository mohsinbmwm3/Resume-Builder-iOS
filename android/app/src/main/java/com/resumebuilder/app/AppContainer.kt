package com.resumebuilder.app

import android.content.Context
import com.resumebuilder.app.data.Prefs

/** Holds the app-wide singletons. Later phases add the database, AI client, account and sync here. */
class AppContainer(val context: Context) {
    val prefs = Prefs(context)
}
