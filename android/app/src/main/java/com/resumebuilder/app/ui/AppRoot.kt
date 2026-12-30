package com.resumebuilder.app.ui

import androidx.compose.animation.AnimatedContent
import androidx.compose.animation.core.FastOutSlowInEasing
import androidx.compose.animation.core.tween
import androidx.compose.animation.fadeIn
import androidx.compose.animation.fadeOut
import androidx.compose.animation.slideInHorizontally
import androidx.compose.animation.slideOutHorizontally
import androidx.compose.animation.togetherWith
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.padding
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.Badge
import androidx.compose.material.icons.filled.Description
import androidx.compose.material.icons.filled.Email
import androidx.compose.material.icons.filled.Work
import androidx.compose.material3.Icon
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.NavigationBar
import androidx.compose.material3.NavigationBarItem
import androidx.compose.material3.Scaffold
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.collectAsState
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.vector.ImageVector
import androidx.compose.ui.unit.dp
import androidx.navigation.compose.NavHost
import androidx.navigation.compose.composable
import androidx.navigation.compose.rememberNavController
import com.resumebuilder.app.AppContainer
import com.resumebuilder.app.ui.account.AccountScreen
import com.resumebuilder.app.ui.account.SyncToolbar
import com.resumebuilder.app.ui.ai.AiSettingsScreen
import com.resumebuilder.app.ui.ats.AtsCheckScreen
import com.resumebuilder.app.ui.scan.ScanScreen
import com.resumebuilder.app.ui.apps.LocalJobCheck
import com.resumebuilder.app.ui.resumes.LocalScanScreen
import com.resumebuilder.app.ui.ai.JournalScreen
import com.resumebuilder.app.ui.ai.aiEditorAddOns
import com.resumebuilder.app.ui.ai.aiLetterDrafter
import com.resumebuilder.app.ui.cover.LocalLetterDrafter
import com.resumebuilder.app.ui.resumes.LocalEditorAddOns
import com.resumebuilder.app.ui.apps.ApplicationsScreen
import com.resumebuilder.app.ui.cover.CoverLettersScreen
import com.resumebuilder.app.ui.career.CareerExtras
import com.resumebuilder.app.ui.career.CareerScreen
import com.resumebuilder.app.ui.career.TailorScreen
import com.resumebuilder.app.ui.resumes.EditorScreen
import com.resumebuilder.app.ui.resumes.ResumeListScreen
import com.resumebuilder.app.ui.settings.ReviewPrompt
import com.resumebuilder.app.ui.settings.SettingsScreen
import com.resumebuilder.app.ui.settings.TourScreen
import java.util.UUID

enum class MainTab(val label: String, val icon: ImageVector) {
    Resumes("Resumes", Icons.Filled.Description),
    Career("Career", Icons.Filled.Badge),
    CoverLetters("Cover letters", Icons.Filled.Email),
    Applications("Applications", Icons.Filled.Work)
}

object Routes {
    const val Home = "home"
    const val AiSettings = "ai-settings"
    const val Account = "account"
    const val Settings = "settings"
    const val Tour = "tour"
    const val Editor = "resume/{id}"
    fun editor(id: UUID) = "resume/$id"
}

/** The app's home: four tabs, the same as on iPhone. Resumes open full screen on top of them. */
@Composable
fun AppRoot(container: AppContainer) {
    val nav = rememberNavController()
    val context = androidx.compose.ui.platform.LocalContext.current
    val tourDone by container.prefs.tourDone.collectAsState()
    androidx.compose.runtime.LaunchedEffect(Unit) {
        ReviewPrompt.noteLaunch(container)
        // Wait a moment so the prompt never lands on the first screen the person sees.
        kotlinx.coroutines.delay(20_000)
        ReviewPrompt.maybeAsk(container, context)
    }
    if (!tourDone) {
        TourScreen { container.prefs.setTourDone(true) }
        return
    }
    val slide = tween<androidx.compose.ui.unit.IntOffset>(350, easing = FastOutSlowInEasing)
    val overlay = androidx.compose.runtime.remember { com.resumebuilder.app.ui.components.OverlayHost() }
    androidx.compose.runtime.CompositionLocalProvider(com.resumebuilder.app.ui.components.LocalOverlayHost provides overlay) {
        androidx.compose.foundation.layout.Box(androidx.compose.ui.Modifier.fillMaxSize()) {
    NavHost(nav, startDestination = Routes.Home,
        // Screens slide in from the right and the one underneath moves left a little, like UINavigationController.
        enterTransition = { slideInHorizontally(slide) { it } },
        exitTransition = { slideOutHorizontally(slide) { -it / 3 } },
        popEnterTransition = { slideInHorizontally(slide) { -it / 3 } },
        popExitTransition = { slideOutHorizontally(slide) { it } }
    ) {
        composable(Routes.Home) { Home(container, onOpenResume = { nav.navigate(Routes.editor(it)) }, onOpenAiSettings = { nav.navigate(Routes.AiSettings) }, onOpenAccount = { nav.navigate(Routes.Account) }, onOpenSettings = { nav.navigate(Routes.Settings) }) }
        composable(Routes.Settings) {
            SettingsScreen(container, onOpenAi = { nav.navigate(Routes.AiSettings) }, onOpenAccount = { nav.navigate(Routes.Account) },
                onShowTour = { nav.navigate(Routes.Tour) }, onBack = { nav.popBackStack() })
        }
        composable(Routes.Tour) { TourScreen { nav.popBackStack() } }
        composable(Routes.Account) { AccountScreen(container) { nav.popBackStack() } }
        composable(Routes.AiSettings) { AiSettingsScreen(container) { nav.popBackStack() } }
        composable(Routes.Editor) { entry ->
            val id = runCatching { UUID.fromString(entry.arguments?.getString("id")) }.getOrNull()
            if (id == null) { androidx.compose.runtime.LaunchedEffect(Unit) { nav.popBackStack() }; return@composable }
            androidx.compose.runtime.CompositionLocalProvider(LocalEditorAddOns provides aiEditorAddOns(container) { nav.navigate(Routes.AiSettings) }) {
                EditorScreen(container, id, onBack = { nav.popBackStack() })
            }
        }
    }
            overlay.content?.invoke()
        }
    }
}

@Composable
private fun Home(container: AppContainer, onOpenResume: (UUID) -> Unit, onOpenAiSettings: () -> Unit, onOpenAccount: () -> Unit, onOpenSettings: () -> Unit) {
    val sync: @Composable () -> Unit = { SyncToolbar(container, onOpenAccount) }
    var tab by rememberSaveable { mutableStateOf(MainTab.Resumes) }
    Scaffold(
        containerColor = MaterialTheme.colorScheme.background,
        bottomBar = {
            com.resumebuilder.app.ui.components.FloatingTabBar(
                MainTab.entries.map { com.resumebuilder.app.ui.components.TabSpec(it.label, it.icon) },
                MainTab.entries.indexOf(tab)) { tab = MainTab.entries[it] }
        }
    ) { padding ->
        androidx.compose.runtime.CompositionLocalProvider(
            LocalScanScreen provides { onResume, onClose -> ScanScreen(onResume, onClose) },
            LocalJobCheck provides { resume, jd, onClose -> AtsCheckScreen(resume, jd, onClose) }
        ) { Box(Modifier.fillMaxSize().padding(bottom = padding.calculateBottomPadding())) {
            AnimatedContent(tab, transitionSpec = { fadeIn(tween(220)) togetherWith fadeOut(tween(140)) }, label = "tab") { shown ->
            when (shown) {
                MainTab.Resumes -> ResumeListScreen(container, onOpenResume, extraMenu = listOf("Account" to onOpenAccount, "AI settings" to onOpenAiSettings, "Settings" to onOpenSettings), trailing = sync)
                MainTab.Career -> CareerScreen(container, CareerExtras(
                    tailor = { close, created -> TailorScreen(container, close, created) },
                    journal = { close -> JournalScreen(container, close) }), trailing = sync, onOpenResume = onOpenResume)
                MainTab.CoverLetters -> androidx.compose.runtime.CompositionLocalProvider(LocalLetterDrafter provides aiLetterDrafter(container)) { CoverLettersScreen(container, sync) }
                MainTab.Applications -> ApplicationsScreen(container, sync)
            }
            }
        } }
    }
}
