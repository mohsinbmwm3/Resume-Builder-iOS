package com.resumebuilder.app

import android.app.Application

class ResumeBuilderApp : Application() {
    lateinit var container: AppContainer
        private set

    override fun onCreate() {
        super.onCreate()
        container = AppContainer(this)
        com.resumebuilder.app.util.ExportFiles.purgeOld(this)
    }
}
