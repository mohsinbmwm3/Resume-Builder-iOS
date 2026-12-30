package com.resumebuilder.app.scan

import com.resumebuilder.app.data.ContactValidation
import com.resumebuilder.app.data.Item
import com.resumebuilder.app.data.LinkItem
import com.resumebuilder.app.data.Person
import com.resumebuilder.app.data.Resume
import com.resumebuilder.app.data.Section
import com.resumebuilder.app.data.SectionKind
import com.resumebuilder.app.data.Theme
import java.time.Instant
import java.time.LocalDate
import java.time.ZoneId

class ParsedItem(
    var headline: String = "", var subheadline: String? = null, var start: Instant? = null, var end: Instant? = null,
    val bullets: MutableList<String> = mutableListOf()
) {
    val isEmpty get() = headline.isEmpty() && subheadline == null && start == null && bullets.isEmpty()
}

class ParsedSection(val kind: SectionKind, val title: String, val items: List<ParsedItem>)

class ParsedResume(
    var name: String = "", var headline: String = "", var email: String = "", var phone: String = "", var location: String = "",
    val links: MutableList<LinkItem> = mutableListOf(), val sections: MutableList<ParsedSection> = mutableListOf()
) {
    val isEmpty get() = name.isEmpty() && sections.isEmpty()

    /** A new resume built from the parsed text. */
    fun makeResume(layout: ScanLayout): Resume {
        val person = Person(name, headline, email, phone, location, links)
        val secs = sections.map { p ->
            Section(p.kind.raw, p.title, items = p.items.map { Item(it.headline, it.subheadline, it.start, it.end, null, it.bullets.toList()) })
        }
        val theme = Theme(template = layout.template.raw, accentHex = layout.accentHex ?: Theme().accentHex)
        return Resume(title = if (name.isEmpty()) "Scanned resume" else "$name (scanned)", person = person, sections = secs, theme = theme)
    }
}

/**
 * Turns recognized text lines into a structured resume with plain rules (section headings, date ranges,
 * bullets, contact patterns), so it runs on any device. The result is always editable afterwards.
 */
object ResumeTextParser {
    fun parse(rawLines: List<String>): ParsedResume {
        val lines = rawLines.map { it.trim() }.filter { it.isNotEmpty() && !isPageNumber(it) }
        val result = ParsedResume()
        if (lines.isEmpty()) return result

        val headings = lines.mapIndexedNotNull { i, line -> heading(line)?.let { Triple(i, it.first, it.second) } }
        val headerEnd = headings.firstOrNull()?.first ?: minOf(lines.size, 8)
        parseHeader(lines.subList(0, headerEnd), result)

        headings.forEachIndexed { n, h ->
            val end = if (n + 1 < headings.size) headings[n + 1].first else lines.size
            val from = h.first + 1
            val body = if (from < end) lines.subList(from, end) else emptyList()
            if (body.isEmpty()) return@forEachIndexed
            val items = parseBody(body, h.second)
            if (items.isNotEmpty()) result.sections += ParsedSection(h.second, h.third, items)
        }
        // No headings at all: keep the text as a summary so nothing is lost.
        if (result.sections.isEmpty() && lines.size > headerEnd) {
            result.sections += ParsedSection(SectionKind.Summary, "Summary", listOf(ParsedItem(headline = lines.subList(headerEnd, lines.size).joinToString(" "))))
        }
        return result
    }

    private val headingMap: Map<String, Pair<SectionKind, String>> = mapOf(
        "summary" to (SectionKind.Summary to "Summary"), "professional summary" to (SectionKind.Summary to "Summary"),
        "profile" to (SectionKind.Summary to "Summary"), "objective" to (SectionKind.Summary to "Summary"),
        "career objective" to (SectionKind.Summary to "Summary"), "about me" to (SectionKind.Summary to "Summary"), "about" to (SectionKind.Summary to "Summary"),
        "experience" to (SectionKind.Experience to "Experience"), "work experience" to (SectionKind.Experience to "Experience"),
        "professional experience" to (SectionKind.Experience to "Experience"), "employment" to (SectionKind.Experience to "Experience"),
        "employment history" to (SectionKind.Experience to "Experience"), "work history" to (SectionKind.Experience to "Experience"),
        "career history" to (SectionKind.Experience to "Experience"),
        "education" to (SectionKind.Education to "Education"), "academic background" to (SectionKind.Education to "Education"),
        "academics" to (SectionKind.Education to "Education"), "qualifications" to (SectionKind.Education to "Education"),
        "skills" to (SectionKind.Skills to "Skills"), "technical skills" to (SectionKind.Skills to "Skills"), "key skills" to (SectionKind.Skills to "Skills"),
        "core competencies" to (SectionKind.Skills to "Skills"), "skills and tools" to (SectionKind.Skills to "Skills"), "tech stack" to (SectionKind.Skills to "Skills"),
        "projects" to (SectionKind.Projects to "Projects"), "personal projects" to (SectionKind.Projects to "Projects"),
        "key projects" to (SectionKind.Projects to "Projects"), "academic projects" to (SectionKind.Projects to "Projects"),
        "achievements" to (SectionKind.Achievements to "Achievements"), "accomplishments" to (SectionKind.Achievements to "Achievements"),
        "awards" to (SectionKind.Achievements to "Awards"), "honors" to (SectionKind.Achievements to "Honors"),
        "certifications" to (SectionKind.Achievements to "Certifications"), "certificates" to (SectionKind.Achievements to "Certifications"),
        "languages" to (SectionKind.Custom to "Languages"), "interests" to (SectionKind.Custom to "Interests"), "hobbies" to (SectionKind.Custom to "Interests"),
        "volunteering" to (SectionKind.Custom to "Volunteering"), "volunteer experience" to (SectionKind.Custom to "Volunteering"),
        "publications" to (SectionKind.Custom to "Publications"), "references" to (SectionKind.Custom to "References"),
        "training" to (SectionKind.Custom to "Training"), "courses" to (SectionKind.Custom to "Courses"), "activities" to (SectionKind.Custom to "Activities")
    )

    fun heading(line: String): Pair<SectionKind, String>? {
        if (line.split(' ').filter { it.isNotEmpty() }.size > 4 || line.length > 36) return null
        val key = line.lowercase().trim(':', '-', '–', '—', '•', '|', '·', ' ', '\t').replace("&", "and")
        return headingMap[key]
    }

    private fun isPageNumber(line: String): Boolean {
        val t = line.lowercase()
        if (t.all { it.isDigit() } && t.length <= 2) return true
        return Regex("^page\\s+\\d+(\\s+of\\s+\\d+)?$").matches(t)
    }

    private val emailRe = Regex("[A-Za-z0-9._%+\\-]+@[A-Za-z0-9\\-]+(?:\\.[A-Za-z0-9\\-]+)*\\.[A-Za-z]{2,}")
    private val urlRe = Regex("(?:https?://)?(?:www\\.)?[A-Za-z0-9\\-]+(?:\\.[A-Za-z0-9\\-]+)*\\.(?:com|io|dev|me|net|org|co|app|in)(?:/[^\\s,|]*)?")
    private val phoneRe = Regex("\\+?\\d[\\d\\s().\\-]{7,}\\d")
    private val yearRangeRe = Regex("^(19|20)\\d{2}\\s*[-–]\\s*(19|20)\\d{2}$")

    private fun parseHeader(lines: List<String>, result: ParsedResume) {
        val leftovers = mutableListOf<String>()
        for (original in lines) {
            var line = original
            emailRe.find(line)?.let { m -> if (result.email.isEmpty()) result.email = m.value; line = line.removeRange(m.range) }
            while (true) {
                val m = urlRe.find(line) ?: break
                val found = m.value
                ContactValidation.normalizedUrl(found)?.let { url ->
                    val host = (ContactValidation.hostOf(url) ?: found).replace("www.", "")
                    val label = if ("linkedin" in host) "LinkedIn" else if ("github" in host) "GitHub" else host
                    if (result.links.none { it.url == url }) result.links += LinkItem(label = label, url = url)
                }
                line = line.removeRange(m.range)
            }
            phoneRe.find(line)?.let { m ->
                val cand = m.value
                if (!yearRangeRe.matches(cand) && ContactValidation.isValidPhone(cand)) {
                    if (result.phone.isEmpty()) result.phone = ContactValidation.sanitizePhone(cand).trim()
                    line = line.removeRange(m.range)
                }
            }
            val cleaned = line.replace(Regex("[|•·▪●]"), " ")
                .replace(Regex("(?i)\\b(email|e-mail|phone|mobile|tel|linkedin|github|portfolio|website)\\s*:?"), " ")
                .trim(' ', ',', ';', ':', '-', '–', '—', '\t')
            if (cleaned.length > 1) leftovers += cleaned.replace(Regex("\\s{2,}"), " ")
        }
        for (text in leftovers) {
            when {
                result.name.isEmpty() -> result.name = text
                result.location.isEmpty() && looksLikeLocation(text) -> result.location = text
                result.headline.isEmpty() && text.length <= 70 -> result.headline = text
            }
        }
    }

    private fun looksLikeLocation(t: String) = ',' in t && t.length <= 40 && t.none { it.isDigit() } && t.split(' ').filter { it.isNotEmpty() }.size <= 5

    private fun parseBody(lines: List<String>, kind: SectionKind): List<ParsedItem> = when (kind) {
        SectionKind.Summary -> lines.joinToString(" ") { stripBullet(it).second }.let { if (it.isEmpty()) emptyList() else listOf(ParsedItem(headline = it)) }
        SectionKind.Skills -> parseSkills(lines)
        else -> parseEntries(lines, kind)
    }

    private fun parseSkills(lines: List<String>): List<ParsedItem> {
        val items = mutableListOf<ParsedItem>()
        val loose = ParsedItem()
        for (line in lines) {
            val text = stripBullet(line).second
            val colon = text.indexOf(':')
            if (colon in 0..32 && !text.lowercase().startsWith("http")) {
                val category = text.substring(0, colon).trim()
                val rest = text.substring(colon + 1).trim()
                items += ParsedItem(headline = category, bullets = if (rest.isEmpty()) mutableListOf() else mutableListOf(rest))
            } else if (items.isNotEmpty() && items.last().bullets.isNotEmpty() && isContinuation(items.last().bullets.last(), text)) {
                val last = items.last(); last.bullets[last.bullets.size - 1] = last.bullets.last() + " " + text
            } else loose.bullets += text
        }
        if (loose.bullets.isNotEmpty()) items.add(0, loose)
        return items
    }

    private fun parseEntries(lines: List<String>, kind: SectionKind): List<ParsedItem> {
        val items = mutableListOf<ParsedItem>()
        var current: ParsedItem? = null
        var lastWasBullet = false
        fun flush() { current?.let { if (!it.isEmpty) items += it }; current = null }

        for (line in lines) {
            val (isBullet, text) = stripBullet(line)
            if (isBullet) {
                if (current == null) current = ParsedItem()
                current!!.bullets += text
                lastWasBullet = true
                continue
            }
            // A wrapped bullet line continues the previous bullet.
            val c0 = current
            if (lastWasBullet && c0 != null && c0.bullets.isNotEmpty() && isContinuation(c0.bullets.last(), text) && extractDateRange(text).second == null) {
                c0.bullets[c0.bullets.size - 1] = c0.bullets.last() + " " + text
                continue
            }
            lastWasBullet = false
            val (clean, range) = extractDateRange(text)

            if (kind == SectionKind.Achievements) {
                flush(); current = ParsedItem(headline = clean.ifEmpty { text }); continue
            }
            if (range != null) {
                val c = current
                if (clean.isEmpty() && c != null && c.start == null && c.bullets.isEmpty()) { c.start = range.first; c.end = range.second }
                else { flush(); current = ParsedItem(headline = clean, start = range.first, end = range.second) }
                continue
            }
            val c = current
            if (c != null && c.bullets.isEmpty()) {
                if (c.headline.isEmpty()) c.headline = text
                else if (c.subheadline == null) c.subheadline = text
                else { flush(); current = ParsedItem(headline = text) }
            } else { flush(); current = ParsedItem(headline = text) }
        }
        flush()
        return items
    }

    fun stripBullet(line: String): Pair<Boolean, String> {
        val m = Regex("^\\s*(?:[•●▪■◦·»›*]|[-–—])\\s*").find(line)
        return if (m != null) true to line.substring(m.range.last + 1).trim() else false to line
    }

    /** True when [line] looks like the rest of a sentence that wrapped onto a new line. */
    private fun isContinuation(previous: String, line: String): Boolean {
        val first = line.firstOrNull() ?: return false
        if (first.isLowerCase() || first.isDigit()) return true
        if (previous.lastOrNull()?.let { it in ",;(&/" } == true) return true
        val connectors = setOf("a", "an", "and", "as", "at", "by", "for", "from", "in", "of", "on", "or", "the", "to", "with")
        val lastWord = previous.lowercase().split(' ').lastOrNull { it.isNotEmpty() }
        return lastWord != null && lastWord in connectors
    }

    private val months = listOf("jan", "feb", "mar", "apr", "may", "jun", "jul", "aug", "sep", "oct", "nov", "dec")
    private const val datePoint = "(?:(?:Jan|Feb|Mar|Apr|May|Jun|Jul|Aug|Sep|Sept|Oct|Nov|Dec)[a-z]*\\.?,?\\s+)?(?:19|20)\\d{2}"
    private val rangeRe = Regex("($datePoint)\\s*(?:-|–|—|to)\\s*($datePoint|Present|Current|Now|Today|Ongoing)", RegexOption.IGNORE_CASE)

    /** Removes a "Jan 2020 – Present" style range from the line. The end is null for "Present". */
    fun extractDateRange(line: String): Pair<String, Pair<Instant, Instant?>?> {
        val m = rangeRe.find(line) ?: return line to null
        val start = parsePoint(m.groupValues[1]) ?: return line to null
        val endText = m.groupValues[2]
        val isPresent = endText.lowercase() in setOf("present", "current", "now", "today", "ongoing")
        val end = if (isPresent) null else parsePoint(endText)
        if (!isPresent && end == null) return line to null
        val clean = line.removeRange(m.range).trim(' ', ',', ';', ':', '|', '-', '–', '—', '(', ')', '\t')
        return clean to (start to end)
    }

    private fun parsePoint(text: String): Instant? {
        val year = Regex("(?:19|20)\\d{2}").find(text)?.value?.toIntOrNull() ?: return null
        val lower = text.lowercase()
        val month = (months.indexOfFirst { it in lower }.takeIf { it >= 0 } ?: 0) + 1
        return LocalDate.of(year, month, 1).atStartOfDay(ZoneId.systemDefault()).toInstant()
    }
}
