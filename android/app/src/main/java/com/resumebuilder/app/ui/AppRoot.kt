package com.resumebuilder.app.ui

import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.padding
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.outlined.Description
import androidx.compose.material.icons.outlined.Email
import androidx.compose.material.icons.outlined.Badge
import androidx.compose.material.icons.outlined.Work
import androidx.compose.material3.Icon
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.NavigationBar
import androidx.compose.material3.NavigationBarItem
import androidx.compose.material3.Scaffold
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.vector.ImageVector
import com.resumebuilder.app.AppContainer

enum class MainTab(val label: String, val icon: ImageVector) {
    Resumes("Resumes", Icons.Outlined.Description),
    Career("Career", Icons.Outlined.Badge),
    CoverLetters("Cover letters", Icons.Outlined.Email),
    Applications("Applications", Icons.Outlined.Work)
}

/** The app's home: four tabs, the same as on iPhone. */
@Composable
fun AppRoot(container: AppContainer) {
    var tab by rememberSaveable { mutableStateOf(MainTab.Resumes) }
    Scaffold(
        containerColor = MaterialTheme.colorScheme.background,
        bottomBar = {
            NavigationBar {
                MainTab.entries.forEach { t ->
                    NavigationBarItem(
                        selected = tab == t,
                        onClick = { tab = t },
                        icon = { Icon(t.icon, contentDescription = null) },
                        label = { Text(t.label) }
                    )
                }
            }
        }
    ) { padding ->
        TabHost(tab, container, padding)
    }
}

@Composable
private fun TabHost(tab: MainTab, container: AppContainer, padding: PaddingValues) {
    Box(Modifier.fillMaxSize().padding(padding)) {
        when (tab) {
            MainTab.Resumes -> Placeholder("Resumes")
            MainTab.Career -> Placeholder("Career")
            MainTab.CoverLetters -> Placeholder("Cover letters")
            MainTab.Applications -> Placeholder("Applications")
        }
    }
}

@Composable
private fun Placeholder(title: String) {
    Column(Modifier.fillMaxSize(), horizontalAlignment = Alignment.CenterHorizontally) {
        Box(Modifier.fillMaxSize(), contentAlignment = Alignment.Center) {
            Text(title, style = MaterialTheme.typography.titleLarge)
        }
    }
}
