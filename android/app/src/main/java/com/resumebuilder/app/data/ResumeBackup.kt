package com.resumebuilder.app.data

import kotlinx.serialization.json.Json

class BackupException(message: String) : Exception(message)

/** Backup files: the same format as the iPhone app, so a file made on one opens on the other. */
object ResumeBackup {
    private val pretty = Json {
        prettyPrint = true; encodeDefaults = true; explicitNulls = false; ignoreUnknownKeys = true
    }

    fun encode(resumes: List<Resume>): String {
        // Sorted keys, to match what the iPhone writes.
        val text = pretty.encodeToString(ResumeFile.serializer(), ResumeFile(resumes = resumes))
        return pretty.encodeToString(
            kotlinx.serialization.json.JsonElement.serializer(),
            sortKeys(pretty.parseToJsonElement(text))
        )
    }

    private fun sortKeys(e: kotlinx.serialization.json.JsonElement): kotlinx.serialization.json.JsonElement = when (e) {
        is kotlinx.serialization.json.JsonObject ->
            kotlinx.serialization.json.JsonObject(e.entries.sortedBy { it.key }.associate { it.key to sortKeys(it.value) })
        is kotlinx.serialization.json.JsonArray -> kotlinx.serialization.json.JsonArray(e.map(::sortKeys))
        else -> e
    }

    /** Reads a backup into new resumes with fresh ids, so importing never overwrites what is already there. */
    fun decode(text: String): List<Resume> {
        val file = try {
            DocJson.json.decodeFromString(ResumeFile.serializer(), text)
        } catch (e: Exception) {
            throw BackupException("That file isn't a resume backup from this app.")
        }
        if (file.schemaVersion > ResumeFile.CURRENT_VERSION) {
            throw BackupException("That backup was made by a newer version of the app (format ${file.schemaVersion}). Update the app to open it.")
        }
        if (file.resumes.isEmpty()) throw BackupException("The backup has no resumes in it.")
        return file.resumes.map(::sanitized)
    }

    /** Clamps values the same way the iPhone app does, and gives the resume a new id. */
    fun sanitized(r: Resume): Resume {
        val t = r.theme
        return r.copy(
            id = newId(),
            theme = t.copy(
                template = if (ResumeTemplateIds.all.contains(t.template)) t.template else "classic",
                bodySize = t.bodySize.coerceIn(9.0, 13.0),
                marginPt = t.marginPt.coerceIn(24.0, 72.0),
                spacingScale = t.spacingScale.coerceIn(0.6, 1.6),
                pageFormat = if (t.pageFormat == "a4") "a4" else "usLetter"
            ),
            layoutMode = if (r.layoutMode == "freeform") "freeform" else "structured"
        )
    }
}

object ResumeTemplateIds {
    val all = listOf(
        "modern", "accent", "banner", "sidebar", "ribbon", "profile", "timeline", "spotlight",
        "classic", "compact", "plain", "elegant", "concise", "executive"
    )
}
