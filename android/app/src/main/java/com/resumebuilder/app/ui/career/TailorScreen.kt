package com.resumebuilder.app.ui.career

import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.verticalScroll
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.NoteAdd
import androidx.compose.material3.DropdownMenu
import androidx.compose.material3.DropdownMenuItem
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.OutlinedButton
import androidx.compose.material3.Scaffold
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.runtime.Composable
import androidx.compose.runtime.collectAsState
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.unit.dp
import com.resumebuilder.app.AppContainer
import com.resumebuilder.app.career.CareerSnapshot
import com.resumebuilder.app.career.CareerTailor
import com.resumebuilder.app.career.Keyword
import com.resumebuilder.app.career.TailorOptions
import com.resumebuilder.app.data.Person
import com.resumebuilder.app.ui.components.CardSection
import com.resumebuilder.app.ui.components.Field
import com.resumebuilder.app.ui.components.PrimaryButton
import com.resumebuilder.app.ui.components.ScreenBar
import kotlinx.coroutines.launch
import java.util.UUID

/** Make a resume for one job from the career profile. */
@Composable
fun TailorScreen(container: AppContainer, onClose: () -> Unit, onCreated: (UUID) -> Unit) {
    val repo = container.repo
    val profiles by repo.careerProfiles().collectAsState(initial = emptyList())
    val items by repo.careerItems().collectAsState(initial = emptyList())
    val achievements by repo.achievements().collectAsState(initial = emptyList())
    val skills by repo.careerSkills().collectAsState(initial = emptyList())
    val applications by repo.applications().collectAsState(initial = emptyList())
    val scope = rememberCoroutineScope()

    var targetTitle by remember { mutableStateOf("") }
    var jobDescription by remember { mutableStateOf("") }
    var bullets by remember { mutableIntStateOf(4) }
    var menu by remember { mutableStateOf(false) }

    val snapshot = CareerSnapshot(profiles.firstOrNull()?.person ?: Person(), profiles.firstOrNull()?.summary ?: "", items, achievements, skills)
    val plan = remember(snapshot, targetTitle, jobDescription, bullets) {
        CareerTailor.plan(snapshot, TailorOptions(targetTitle, jobDescription, bullets))
    }
    val hasJob = jobDescription.isNotBlank()

    Scaffold(containerColor = MaterialTheme.colorScheme.background, topBar = { ScreenBar("Tailor a resume", onClose) }) { padding ->
        Column(Modifier.padding(padding).padding(16.dp).verticalScroll(rememberScrollState()), verticalArrangement = Arrangement.spacedBy(16.dp)) {
            CardSection("Target job") {
                Field(targetTitle, { targetTitle = it }, "Job title, for example Product designer")
                if (applications.isNotEmpty()) {
                    androidx.compose.foundation.layout.Box {
                        OutlinedButton({ menu = true }) { Text("Fill from a tracked application") }
                        DropdownMenu(menu, { menu = false }) {
                            applications.forEach { app ->
                                DropdownMenuItem({ Text("${app.role.ifEmpty { "Role" }}, ${app.company}") }, {
                                    menu = false; targetTitle = app.role; jobDescription = app.jobDescription
                                })
                            }
                        }
                    }
                }
            }
            CardSection("Job description") {
                Field(jobDescription, { jobDescription = it }, "Paste the posting", singleLine = false, minLines = 6)
                Text("Paste the posting. We pick the achievements and skills in your profile that match its key terms.",
                    style = MaterialTheme.typography.bodySmall, color = MaterialTheme.colorScheme.onSurfaceVariant)
            }
            CardSection("Length") {
                Row(Modifier.fillMaxWidth(), verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.SpaceBetween) {
                    Text("Up to $bullets bullets per role")
                    Row {
                        TextButton({ if (bullets > 1) bullets-- }) { Text("−") }
                        TextButton({ if (bullets < 8) bullets++ }) { Text("+") }
                    }
                }
            }
            CardSection("Preview") {
                Line("Experience entries", plan.jobs.size.toString())
                Line("Achievements used", "${plan.includedAchievements} of ${plan.totalAchievements}")
                if (hasJob) {
                    Line("Match with this job", "${plan.coverage}%")
                    Line("Whole profile would match", "${plan.profileCoverage}%")
                    Terms("Matched terms", plan.matched)
                    Terms("Not in this resume", plan.missing)
                }
                Text("Match is how many of the job's key terms appear in your resume. It isn't an ATS score or a hiring chance. We only use what's in your profile, so add real experience for any missing terms that apply to you.",
                    style = MaterialTheme.typography.bodySmall, color = MaterialTheme.colorScheme.onSurfaceVariant)
            }
            PrimaryButton("Create resume", {
                val title = targetTitle.trim().ifEmpty { "Tailored resume" }
                scope.launch {
                    val r = CareerTailor.makeResume(plan, title)
                    repo.save(r)
                    onCreated(r.id)
                }
            }, icon = Icons.Default.NoteAdd)
        }
    }
}

@Composable
private fun Line(title: String, value: String) {
    Row(Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.SpaceBetween) {
        Text(title); Text(value, color = MaterialTheme.colorScheme.onSurfaceVariant)
    }
}

@Composable
private fun Terms(title: String, list: List<Keyword>) {
    if (list.isEmpty()) return
    Column(verticalArrangement = Arrangement.spacedBy(2.dp)) {
        Text(title, style = MaterialTheme.typography.bodyMedium)
        Text(list.take(15).joinToString(", ") { it.display }, style = MaterialTheme.typography.bodySmall, color = MaterialTheme.colorScheme.onSurfaceVariant)
    }
}
