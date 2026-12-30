package com.resumebuilder.app.ui

import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.padding
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.outlined.Badge
import androidx.compose.material.icons.outlined.Description
import androidx.compose.material.icons.outlined.Email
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
import androidx.navigation.compose.NavHost
import androidx.navigation.compose.composable
import androidx.navigation.compose.rememberNavController
import com.resumebuilder.app.AppContainer
import com.resumebuilder.app.ui.career.CareerExtras
import com.resumebuilder.app.ui.career.CareerScreen
import com.resumebuilder.app.ui.career.TailorScreen
import com.resumebuilder.app.ui.resumes.EditorScreen
import com.resumebuilder.app.ui.resumes.ResumeListScreen
import java.util.UUID

enum class MainTab(val label: String, val icon: ImageVector) {
    Resumes("Resumes", Icons.Outlined.Description),
    Career("Career", Icons.Outlined.Badge),
    CoverLetters("Cover letters", Icons.Outlined.Email),
    Applications("Applications", Icons.Outlined.Work)
}

object Routes {
    const val Home = "home"
    const val Editor = "resume/{id}"
    fun editor(id: UUID) = "resume/$id"
}

/** The app's home: four tabs, the same as on iPhone. Resumes open full screen on top of them. */
@Composable
fun AppRoot(container: AppContainer) {
    val nav = rememberNavController()
    NavHost(nav, startDestination = Routes.Home) {
        composable(Routes.Home) { Home(container, onOpenResume = { nav.navigate(Routes.editor(it)) }) }
        composable(Routes.Editor) { entry ->
            val id = UUID.fromString(entry.arguments?.getString("id"))
            EditorScreen(container, id, onBack = { nav.popBackStack() })
        }
    }
}

@Composable
private fun Home(container: AppContainer, onOpenResume: (UUID) -> Unit) {
    var tab by rememberSaveable { mutableStateOf(MainTab.Resumes) }
    Scaffold(
        containerColor = MaterialTheme.colorScheme.background,
        bottomBar = {
            NavigationBar {
                MainTab.entries.forEach { t ->
                    NavigationBarItem(tab == t, { tab = t }, { Icon(t.icon, null) }, label = { Text(t.label) })
                }
            }
        }
    ) { padding ->
        Box(Modifier.fillMaxSize().padding(padding)) {
            when (tab) {
                MainTab.Resumes -> ResumeListScreen(container, onOpenResume, extraMenu = emptyList())
                MainTab.Career -> CareerScreen(container, CareerExtras(tailor = { close, created -> TailorScreen(container, close, created) }), onOpenResume = onOpenResume)
                MainTab.CoverLetters -> Placeholder("Cover letters")
                MainTab.Applications -> Placeholder("Applications")
            }
        }
    }
}

@Composable
private fun Placeholder(title: String) {
    Box(Modifier.fillMaxSize(), contentAlignment = Alignment.Center) { Text(title, style = MaterialTheme.typography.titleLarge) }
}
