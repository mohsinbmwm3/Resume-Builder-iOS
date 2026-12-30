package com.resumebuilder.app.render

import com.resumebuilder.app.data.ContactValidation
import com.resumebuilder.app.data.Resume
import com.resumebuilder.app.data.SectionKind
import java.time.Instant
import java.time.ZoneId
import java.time.format.DateTimeFormatter
import java.util.Locale

object ResumeDateFormatter {
    private val monthYear = DateTimeFormatter.ofPattern("MMM yyyy", Locale.US)

    fun month(d: Instant): String = monthYear.format(d.atZone(ZoneId.systemDefault()))

    /** "Jan 2022–Present", "Aug 2010–May 2014", "May 2014", or null. */
    fun range(start: Instant?, end: Instant?): String? = when {
        start != null && end != null -> "${month(start)}–${month(end)}"
        start != null -> "${month(start)}–Present"
        end != null -> month(end)
        else -> null
    }
}

/** A plain-value snapshot of a resume, ready to draw. Preview, thumbnails and PDF all use it. */
class ResumeDocument(resume: Resume) {
    data class Link(val label: String, val url: String)

    sealed class Node {
        data class Entry(val title: String, val subtitle: String?, val dates: String?, val location: String?) : Node()
        data class Paragraph(val text: String) : Node()
        data class Bullet(val text: String) : Node()
    }

    data class Block(val kind: SectionKind, val title: String, val nodes: List<Node>)

    val name: String
    val headline: String
    val contactParts: List<String>
    val email: String?
    val links: List<Link>
    val blocks: List<Block>
    val photo: ByteArray?
    private val photoKey: Int

    val contactLine get() = contactParts.joinToString("  •  ")

    /** A hash of everything that affects the drawn output. Used to cache renders. */
    val fingerprint: Int
        get() = listOf(name, headline, contactParts, photoKey, links, blocks).hashCode()

    init {
        fun clean(s: String?): String? = s?.trim()?.takeIf { it.isNotEmpty() }

        val person = resume.person
        val built = mutableListOf<Block>()
        for (section in resume.sections) {
            if (!section.isVisible) continue
            val kind = section.sectionKind
            val nodes = mutableListOf<Node>()
            if (kind == SectionKind.Summary) {
                for (item in section.items) {
                    // Summary text lives in headline; blank lines split paragraphs. Bullets win when present.
                    val paragraphs = if (item.bullets.isEmpty()) item.headline.split("\n\n") + (item.subheadline ?: "") else item.bullets
                    for (p in paragraphs) clean(p)?.let { nodes += Node.Paragraph(it) }
                }
            } else {
                for (item in section.items) {
                    val title = clean(item.headline)
                    val subtitle = clean(item.subheadline)
                    val bullets = item.bullets.mapNotNull(::clean)
                    val dates = ResumeDateFormatter.range(item.startDate, item.endDate)
                    val location = clean(item.location)
                    if (title == null && subtitle == null && bullets.isEmpty() && dates == null && location == null) continue
                    nodes += Node.Entry(title ?: "", subtitle, dates, location)
                    bullets.forEach { nodes += Node.Bullet(it) }
                }
            }
            if (nodes.isEmpty()) continue
            built += Block(kind, clean(section.title) ?: kind.defaultTitle, nodes)
        }

        name = clean(person.fullName) ?: ""
        headline = clean(person.headline) ?: ""
        contactParts = listOf(person.email, person.phone, person.location).mapNotNull(::clean)
        email = clean(person.email)?.takeIf { ContactValidation.isValidEmail(it) }
        links = person.links.mapNotNull { l ->
            val url = ContactValidation.normalizedUrl(l.url) ?: return@mapNotNull null
            Link(clean(l.label) ?: ContactValidation.hostOf(url) ?: url, url)
        }
        blocks = built
        photo = resume.photo
        photoKey = resume.photo?.contentHashCode() ?: 0
    }

    /** Blocks in the order a template draws them. "Skills first" moves Summary and Skills to the top. */
    fun blocks(template: ResumeTemplate): List<Block> {
        if (!template.skillsFirst) return blocks
        val summary = blocks.filter { it.kind == SectionKind.Summary }
        val skills = blocks.filter { it.kind == SectionKind.Skills }
        val rest = blocks.filter { it.kind != SectionKind.Summary && it.kind != SectionKind.Skills }
        return summary + skills + rest
    }
}
