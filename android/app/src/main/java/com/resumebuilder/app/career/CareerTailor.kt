package com.resumebuilder.app.career

import com.resumebuilder.app.data.Achievement
import com.resumebuilder.app.data.CareerItem
import com.resumebuilder.app.data.CareerItemKind
import com.resumebuilder.app.data.CareerSkill
import com.resumebuilder.app.data.Item
import com.resumebuilder.app.data.Person
import com.resumebuilder.app.data.Resume
import com.resumebuilder.app.data.Section
import java.util.UUID
import kotlin.math.max
import kotlin.math.roundToInt

/** Everything in the profile, as plain values, so the matching logic doesn't depend on storage. */
data class CareerSnapshot(
    val person: Person,
    val summary: String,
    val items: List<CareerItem>,
    val achievements: List<Achievement>,
    val skills: List<CareerSkill>
) {
    val isEmpty get() = items.isEmpty() && achievements.isEmpty() && skills.isEmpty()
}

data class Keyword(
    /** Lowercased and reduced so "services" matches "service". */
    val stem: String,
    /** How it appeared in the text, for showing to the person. */
    val display: String
)

object KeywordExtractor {
    private val shortAllowed = setOf("ai", "ui", "ux", "qa", "hr", "ml", "go", "c#", "c++", "bi", "ci", "cd", "r")

    val stop: Set<String> = setOf(
        "the", "and", "for", "with", "you", "your", "our", "are", "will", "this", "that", "from", "have", "has", "was",
        "were", "not", "but", "can", "all", "any", "who", "what", "when", "where", "why", "how", "their", "they", "them",
        "its", "into", "out", "per", "such", "than", "then", "also", "both", "each", "other", "more", "most", "some",
        "able", "ability", "about", "across", "after", "among", "being", "between", "through", "within", "without",
        "etc", "including", "include", "includes", "plus", "using", "use", "used", "well", "very", "new", "own",
        "work", "works", "working", "worked", "role", "roles", "job", "jobs", "team", "teams", "company", "companies",
        "experience", "experienced", "years", "year", "skills", "skill", "strong", "good", "great", "excellent", "required",
        "requirements", "requirement", "preferred", "responsibilities", "responsibility", "looking", "seeking", "join",
        "help", "helps", "make", "makes", "ensure", "ensuring", "provide", "provides", "support", "supports", "should",
        "must", "may", "would", "could", "like", "day", "time", "full", "part", "position", "candidate",
        "candidates", "opportunity", "benefits", "salary", "apply", "application", "equal", "employer", "employment",
        "qualifications", "qualification", "knowledge", "understanding", "familiarity", "proven", "demonstrated",
        "highly", "passionate", "motivated", "environment", "business", "people", "high", "level", "based", "related",
        "relevant", "least", "minimum", "degree", "bachelor", "master", "equivalent", "field", "one", "two", "three",
        "many", "multiple", "various", "key", "main", "next", "just", "get", "while", "over", "under", "see"
    )

    private val tokenRegex = Regex("[A-Za-z][A-Za-z0-9+#]*(?:[.\\-][A-Za-z0-9+#]+)*")

    /** Lowercased words worth matching on. Keeps tech terms such as c++, c#, node.js and e-commerce. */
    fun tokens(text: String): List<String> =
        tokenRegex.findAll(text).map { it.value.lowercase() }.filter { it.length >= 3 || it in shortAllowed }.toList()

    fun stem(word: String): String {
        val w = word.lowercase()
        if (w.length > 4 && w.endsWith("ies")) return w.dropLast(3) + "y"
        if (w.length > 4 && w.endsWith("s") && !w.endsWith("ss") && !w.endsWith("us") && !w.endsWith("is")) return w.dropLast(1)
        return w
    }

    /** The set of stems in a text, used to see what a resume covers. */
    fun stems(text: String): Set<String> = tokens(text).filter { it !in stop }.map(::stem).toSet()

    /** The most repeated meaningful words in a job description, most important first. */
    fun topKeywords(text: String, limit: Int = 30): List<Keyword> {
        val counts = HashMap<String, Int>()
        val firstSeen = HashMap<String, Pair<Int, String>>()
        tokens(text).forEachIndexed { index, token ->
            if (token in stop) return@forEachIndexed
            val s = stem(token)
            counts[s] = (counts[s] ?: 0) + 1
            if (s !in firstSeen) firstSeen[s] = index to token
        }
        val ranked = counts.keys.sortedWith { a, b ->
            if (counts[a] != counts[b]) counts[b]!!.compareTo(counts[a]!!) else firstSeen[a]!!.first.compareTo(firstSeen[b]!!.first)
        }
        return ranked.take(limit).map { Keyword(it, firstSeen[it]!!.second) }
    }
}

data class TailorOptions(val targetTitle: String = "", val jobDescription: String = "", val bulletsPerRole: Int = 4)

/** What a tailored resume will contain. Built only from what is in the profile. Nothing is invented. */
data class TailorPlan(
    val person: Person,
    val summary: String,
    val skillGroups: List<Pair<String, List<String>>>,
    val jobs: List<Entry>,
    val education: List<Entry>,
    val certifications: List<Entry>,
    val projects: List<Entry>,
    val highlights: List<String>,
    val keywords: List<Keyword>,
    val matched: List<Keyword>,
    val missing: List<Keyword>,
    /** Percent of the job's key terms that appear in this resume. */
    val coverage: Int,
    /** The same measure for the whole profile, to show what a longer resume could cover. */
    val profileCoverage: Int,
    val includedAchievements: Int,
    val totalAchievements: Int
) {
    data class Entry(val item: CareerItem, val bullets: List<String>)

    val allText: String
        get() {
            val parts = mutableListOf(person.headline, summary)
            parts += skillGroups.flatMap { it.second }
            for (e in jobs + education + certifications + projects) { parts += e.item.title; parts += e.item.organization; parts += e.bullets }
            parts += highlights
            return parts.joinToString("\n")
        }
}

object CareerTailor {
    fun plan(career: CareerSnapshot, options: TailorOptions): TailorPlan {
        val keywords = KeywordExtractor.topKeywords(options.jobDescription)
        val weights = keywordWeights(options.jobDescription, keywords)

        fun score(a: Achievement): Double {
            var total = 0.0
            for (s in KeywordExtractor.stems(a.text)) total += weights[s] ?: 0.0
            for (t in a.tags) total += (weights[KeywordExtractor.stem(t)] ?: 0.0) * 1.5
            if (a.isPinned) total += 2.0
            return total + a.createdAt.epochSecond / 1e13   // newer wins a tie
        }

        val byItem: Map<UUID, List<Achievement>> = career.achievements.filter { it.itemID != null }.groupBy { it.itemID!! }
        val limit = max(1, options.bulletsPerRole)
        var included = 0

        fun entries(kind: CareerItemKind): List<TailorPlan.Entry> =
            career.items.filter { it.kind == kind }.sortedWith(::compareNewestFirst).map { item ->
                val chosen = (byItem[item.id] ?: emptyList()).sortedByDescending(::score).take(limit)
                included += chosen.size
                TailorPlan.Entry(item, chosen.map { it.text.trim() }.filter { it.isNotEmpty() })
            }

        val jobs = entries(CareerItemKind.Job)
        val education = entries(CareerItemKind.Education)
        val certifications = entries(CareerItemKind.Certification)
        val projects = entries(CareerItemKind.Project)

        val highlights = career.achievements.filter { it.itemID == null }.sortedByDescending(::score).take(3)
        included += highlights.size

        val skillGroups = groupedSkills(career.skills, keywords.map { it.stem }.toSet())

        var person = career.person
        val target = options.targetTitle.trim()
        if (target.isNotEmpty()) person = person.copy(headline = target)

        val base = TailorPlan(person, career.summary.trim(), skillGroups, jobs, education, certifications, projects,
            highlights.map { it.text.trim() }, keywords, emptyList(), emptyList(), 0, 0, included, career.achievements.size)

        val resumeStems = KeywordExtractor.stems(base.allText)
        val profileStems = KeywordExtractor.stems(allText(career))
        val matched = keywords.filter { it.stem in resumeStems }
        val missing = keywords.filter { it.stem !in resumeStems }
        return base.copy(
            matched = matched, missing = missing,
            coverage = percent(matched.size, keywords.size),
            profileCoverage = percent(keywords.count { it.stem in profileStems }, keywords.size)
        )
    }

    private fun allText(c: CareerSnapshot): String {
        val parts = mutableListOf(c.person.headline, c.summary)
        parts += c.skills.map { it.name }
        parts += c.items.flatMap { listOf(it.title, it.organization) }
        parts += c.achievements.flatMap { listOf(it.text) + it.tags }
        return parts.joinToString("\n")
    }

    private fun percent(part: Int, whole: Int) = if (whole == 0) 0 else (part.toDouble() / whole * 100).roundToInt()

    private fun compareNewestFirst(a: CareerItem, b: CareerItem): Int = when {
        a.startDate != null && b.startDate != null -> b.startDate.compareTo(a.startDate)
        a.startDate != null -> -1
        b.startDate != null -> 1
        else -> a.title.compareTo(b.title)
    }

    /** More repeated words in the job description count for more. */
    private fun keywordWeights(text: String, keywords: List<Keyword>): Map<String, Double> {
        if (keywords.isEmpty()) return emptyMap()
        val counts = HashMap<String, Int>()
        for (t in KeywordExtractor.tokens(text)) { val s = KeywordExtractor.stem(t); counts[s] = (counts[s] ?: 0) + 1 }
        val top = max(1, keywords.maxOf { counts[it.stem] ?: 1 }).toDouble()
        return keywords.associate { it.stem to 1 + (counts[it.stem] ?: 1) / top }
    }

    /** Skills grouped as entered. Skills the job mentions come first, and the groups with them lead. */
    private fun groupedSkills(skills: List<CareerSkill>, keywordStems: Set<String>): List<Pair<String, List<String>>> {
        fun relevant(s: CareerSkill) = KeywordExtractor.stems(s.name).any { it in keywordStems }
        val order = mutableListOf<String>()
        val groups = HashMap<String, MutableList<CareerSkill>>()
        for (s in skills) {
            val key = s.group.trim().ifEmpty { "Skills" }
            if (key !in groups) order += key
            groups.getOrPut(key) { mutableListOf() } += s
        }
        data class Built(val name: String, val skills: List<String>, val hits: Int)
        val built = order.map { name ->
            val all = groups[name] ?: emptyList<CareerSkill>()
            val sorted = all.withIndex().sortedWith(compareBy<IndexedValue<CareerSkill>>({ !relevant(it.value) }, { it.index })).map { it.value }
            Built(name, sorted.map { it.name }, all.count(::relevant))
        }
        val ordered = if (keywordStems.isEmpty()) built
        else built.withIndex().sortedWith(compareBy<IndexedValue<Built>>({ -it.value.hits }, { it.index })).map { it.value }
        return ordered.map { it.name to it.skills }
    }

    /** A new resume made from a plan. */
    fun makeResume(plan: TailorPlan, title: String): Resume {
        val sections = mutableListOf<Section>()
        if (plan.summary.isNotEmpty()) sections += Section("summary", "Summary", items = listOf(Item(headline = plan.summary)))
        if (plan.skillGroups.isNotEmpty()) {
            sections += Section("skills", "Skills", items = plan.skillGroups.map { Item(headline = it.first, bullets = listOf(it.second.joinToString(", "))) })
        }
        fun nonEmpty(s: String): String? = s.trim().takeIf { it.isNotEmpty() }
        fun experienceItems(entries: List<TailorPlan.Entry>) = entries.map { e ->
            Item(headline = e.item.organization.ifEmpty { e.item.title },
                subheadline = if (e.item.organization.isEmpty()) null else nonEmpty(e.item.title),
                startDate = e.item.startDate, endDate = e.item.endDate, bullets = e.bullets, location = nonEmpty(e.item.location))
        }
        if (plan.jobs.isNotEmpty()) sections += Section("experience", "Experience", items = experienceItems(plan.jobs))
        if (plan.projects.isNotEmpty()) {
            sections += Section("projects", "Projects", items = plan.projects.map { e ->
                Item(headline = e.item.title, subheadline = nonEmpty(e.item.organization), startDate = e.item.startDate, endDate = e.item.endDate, bullets = e.bullets)
            })
        }
        if (plan.education.isNotEmpty()) sections += Section("education", "Education", items = experienceItems(plan.education))
        if (plan.certifications.isNotEmpty()) {
            sections += Section("achievements", "Certifications", items = plan.certifications.map { e ->
                Item(headline = e.item.title, subheadline = nonEmpty(e.item.organization))
            })
        }
        if (plan.highlights.isNotEmpty()) sections += Section("achievements", "Highlights", items = listOf(Item(headline = "", bullets = plan.highlights)))
        return Resume(title = title, person = plan.person, sections = sections)
    }
}
