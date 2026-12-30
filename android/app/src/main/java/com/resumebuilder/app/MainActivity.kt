package com.resumebuilder.app

import android.os.Bundle
import androidx.activity.ComponentActivity
import androidx.activity.compose.setContent
import androidx.activity.enableEdgeToEdge
import androidx.compose.runtime.collectAsState
import androidx.compose.runtime.getValue
import com.resumebuilder.app.data.AppearanceMode
import com.resumebuilder.app.ui.AppRoot
import com.resumebuilder.app.ui.theme.ResumeBuilderTheme

class MainActivity : ComponentActivity() {
    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        enableEdgeToEdge()
        val container = (application as ResumeBuilderApp).container
        setContent {
            val mode by container.prefs.appearance.collectAsState()
            ResumeBuilderTheme(mode = mode) {
                AppRoot(container)
            }
        }
    }
}
