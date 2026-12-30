package com.resumebuilder.app.career

import com.resumebuilder.app.data.Achievement
import com.resumebuilder.app.data.CareerItem
import com.resumebuilder.app.data.CareerItemKind
import com.resumebuilder.app.data.CareerProfile
import com.resumebuilder.app.data.CareerSkill
import com.resumebuilder.app.data.Repository
import com.resumebuilder.app.data.Resume
import com.resumebuilder.app.data.SectionKind
import com.resumebuilder.app.data.now
import kotlinx.coroutines.flow.first
import java.time.Instant
import java.time.ZoneId
import java.util.UUID

/** Turns a finished resume into career profile entries, so nobody has to type their history twice. Running it again adds nothing new. */
object CareerImporter {
    data class Result(var items: Int = 0, var achievements: Int = 0, var skills: Int = 0, var filledDetails: Boolean = false) {
        val isEmpty get() = items == 0 && achievements == 0 && skills == 0 && !filledDetails
        val message: String
            get() {
                if (isEmpty) return "Everything in that resume is already in your profile."
                val parts = mutableListOf<String>()
                if (items > 0) parts += "$items ${if (items == 1) "entry" else "entries"}"
                if (achievements > 0) parts += "$achievements ${if (achievements == 1) "achievement" else "achievements"}"
                if (skills > 0) parts += "$skills ${if (skills == 1) "skill" else "skills"}"
                if (filledDetails) parts += "your contact details and summary"
                return "Added " + parts.joinToString(", ") + "."
            }
    }

    /** Lowercase letters and digits only, so tiny differences in spacing or punctuation don't create duplicates. */
    fun key(text: String) = text.lowercase().filter { it.isLetterOrDigit() }

    private fun itemKey(kind: CareerItemKind, org: String, title: String, start: Instant?): String {
        val year = start?.atZone(ZoneId.systemDefault())?.year ?: 0
        return "${kind.raw}|${key(org)}|${key(title)}|$year"
    }

    /** The profile is a single record. This finds it, or makes an empty one the first time. */
    suspend fun profile(repo: Repository): CareerProfile {
        repo.careerProfiles().first().firstOrNull()?.let { return it }
        val created = CareerProfile()
        repo.save(created)
        return created
    }

    suspend fun importResume(resume: Resume, repo: Repository): Result {
        val result = Result()
        var profile = profile(repo)

        // Details and summary only fill gaps, never overwrite what you already wrote.
        fun fill(current: String, new: String): String =
            if (current.isBlank() && new.isNotBlank()) { result.filledDetails = true; new } else current
        val p = resume.person
        var person = profile.person
        person = person.copy(
            fullName = fill(person.fullName, p.fullName), headline = fill(person.headline, p.headline),
            email = fill(person.email, p.email), phone = fill(person.phone, p.phone), location = fill(person.location, p.location)
        )
        if (person.links.isEmpty() && p.links.isNotEmpty()) { person = person.copy(links = p.links); result.filledDetails = true }
        profile = profile.copy(person = person)

        val existingItems = HashMap<String, CareerItem>()
        for (item in repo.careerItems().first()) existingItems.putIfAbsent(itemKey(item.kind, item.organization, item.title, item.startDate), item)
        val knownAchievements = repo.achievements().first().map { key(it.text) }.toMutableSet()
        val knownSkills = repo.careerSkills().first().map { key(it.name) }.toMutableSet()

        suspend fun addAchievement(text: String, itemId: UUID?) {
            val t = text.trim()
            if (t.isEmpty() || !knownAchievements.add(key(t))) return
            repo.save(Achievement(text = t, itemID = itemId, sourceRaw = "import"))
            result.achievements++
        }

        suspend fun addItem(kind: CareerItemKind, org: String, title: String, location: String, start: Instant?, end: Instant?, bullets: List<String>) {
            val k = itemKey(kind, org, title, start)
            val item = existingItems[k] ?: CareerItem(kindRaw = kind.raw, organization = org, title = title, location = location, startDate = start, endDate = end).also {
                repo.save(it); existingItems[k] = it; result.items++
            }
            for (b in bullets) addAchievement(b, item.id)
        }

        for (section in resume.sections) {
            val items = section.items
            when (section.sectionKind) {
                SectionKind.Summary -> items.firstOrNull()?.let { first ->
                    val text = (if (first.bullets.isEmpty()) first.headline else first.bullets.joinToString("\n\n")).trim()
                    if (profile.summary.isBlank() && text.isNotEmpty()) { profile = profile.copy(summary = text); result.filledDetails = true }
                }
                SectionKind.Experience -> for (i in items.filter { !(it.headline.isEmpty() && (it.subheadline ?: "").isEmpty()) })
                    addItem(CareerItemKind.Job, i.headline, i.subheadline ?: "", i.location ?: "", i.startDate, i.endDate, i.bullets)
                SectionKind.Education -> for (i in items.filter { it.headline.isNotEmpty() })
                    addItem(CareerItemKind.Education, i.headline, i.subheadline ?: "", i.location ?: "", i.startDate, i.endDate, emptyList())
                SectionKind.Projects -> for (i in items.filter { it.headline.isNotEmpty() })
                    addItem(CareerItemKind.Project, i.subheadline ?: "", i.headline, "", i.startDate, i.endDate, i.bullets)
                SectionKind.Achievements -> for (i in items.filter { it.headline.isNotEmpty() })
                    addItem(CareerItemKind.Certification, i.subheadline ?: "", i.headline, "", i.startDate, null, emptyList())
                SectionKind.Skills -> for (group in items) {
                    val name = group.headline.trim()
                    for (line in group.bullets) for (part in splitSkills(line)) {
                        if (knownSkills.add(key(part))) {
                            repo.save(CareerSkill(name = part, group = name.ifEmpty { "Skills" }))
                            result.skills++
                        }
                    }
                }
                SectionKind.Custom -> {}
            }
        }
        if (!result.isEmpty) repo.save(profile.copy(updatedAt = now()))
        return result
    }

    /** "Swift, SwiftUI • Combine; Core Data" becomes four skills. Text after a colon is kept as the skill list. */
    fun splitSkills(line: String): List<String> {
        var text = line
        val colon = text.indexOf(':')
        if (colon in 0..23) text = text.substring(colon + 1)
        return text.split(',', ';', '•', '|', '\n').map { it.trim() }.filter { it.isNotEmpty() && it.length <= 60 }
    }
}
