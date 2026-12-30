package com.resumebuilder.app.ui.ai

import androidx.compose.foundation.layout.Row
import androidx.compose.runtime.Composable
import com.resumebuilder.app.AppContainer
import com.resumebuilder.app.ai.AiContext
import com.resumebuilder.app.ai.AiException
import com.resumebuilder.app.ai.AiInput
import com.resumebuilder.app.ai.AiTask
import com.resumebuilder.app.ai.SpeechTarget
import com.resumebuilder.app.cover.CoverLetterText
import com.resumebuilder.app.ui.cover.LetterDrafter
import com.resumebuilder.app.ui.resumes.EditorAddOns

/** Adds writing help and voice input to the resume editor's fields. */
fun aiEditorAddOns(container: AppContainer, openSettings: () -> Unit) = EditorAddOns(
    summaryTools = { resume, onText ->
        val current = resume.sections.firstOrNull { it.sectionKind == com.resumebuilder.app.data.SectionKind.Summary }?.items?.firstOrNull()?.headline.orEmpty()
        Row {
            VoiceButton(container, SpeechTarget.Summary, { AiContext.text(resume) }) { lines -> onText(listOf(current, lines.joinToString(" ")).filter { it.isNotBlank() }.joinToString("\n\n")) }
            AiWriteMenu(container, WritingKind.Summary, current, { AiContext.text(resume) }, openSettings) { onText(it) }
        }
    },
    headlineTools = { resume, onText ->
        Row {
            VoiceButton(container, SpeechTarget.Title, { "" }) { lines -> onText(lines.firstOrNull().orEmpty()) }
            AiWriteMenu(container, WritingKind.Headline, resume.person.headline, { AiContext.text(resume) }, openSettings) { onText(it) }
        }
    },
    bulletTools = { resume, item, _, onBullets ->
        val role = listOf(item.headline, item.subheadline).filterNotNull().filter { it.isNotBlank() }.joinToString(", ")
        VoiceButton(container, SpeechTarget.Bullets, { "Role: $role" }, label = "Speak") { lines -> onBullets(lines) }
    },
    bulletTextTools = { resume, item, text, onText ->
        val role = listOf(item.headline, item.subheadline).filterNotNull().filter { it.isNotBlank() }.joinToString(", ")
        AiWriteMenu(container, WritingKind.Bullet, text, { "Role: $role" }, openSettings) { onText(it) }
    }
)

/** Writes cover letters with the AI when it is set up, and falls back to a plain template when it isn't or fails. */
fun aiLetterDrafter(container: AppContainer) = LetterDrafter { resume, company, role, manager, jd, tone ->
    val fallback = CoverLetterText.fallbackDraft(resume.person.headline, company, role, tone)
    if (!container.ai.isConfigured || jd.isBlank() && company.isBlank() && role.isBlank()) return@LetterDrafter fallback
    val details = buildString {
        append(AiContext.text(resume, 1800))
        if (company.isNotBlank()) append("\nCompany: $company")
        if (role.isNotBlank()) append("\nRole: $role")
        if (manager.isNotBlank()) append("\nHiring manager: $manager")
    }
    try {
        val r = container.ai.run(AiTask.CoverLetter, AiInput(context = details, jobDescription = jd.ifBlank { "$role at $company" }, tone = tone.title.lowercase()))
        CoverLetterText.tidy(r.text).ifBlank { fallback }
    } catch (e: AiException) { fallback }
}
