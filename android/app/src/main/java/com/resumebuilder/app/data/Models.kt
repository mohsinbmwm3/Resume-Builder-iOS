@file:UseSerializers(UuidSerializer::class, InstantSerializer::class)

package com.resumebuilder.app.data

import kotlinx.serialization.Serializable
import kotlinx.serialization.Transient
import kotlinx.serialization.UseSerializers
import java.time.Instant
import java.util.UUID

fun newId(): UUID = UUID.randomUUID()
fun now(): Instant = Instant.now()

// MARK: Shared pieces

@Serializable
data class LinkItem(
    val id: UUID = newId(),
    val label: String = "",
    val url: String = ""
)

@Serializable
data class Person(
    val fullName: String = "",
    val headline: String = "",
    val email: String = "",
    val phone: String = "",
    val location: String = "",
    val links: List<LinkItem> = emptyList()
)

// MARK: Resume (same shape as ResumeDTO on iPhone)

enum class SectionKind(val raw: String) {
    Summary("summary"), Experience("experience"), Education("education"), Skills("skills"),
    Projects("projects"), Achievements("achievements"), Custom("custom");

    val defaultTitle get() = when (this) {
        Summary -> "Summary"; Experience -> "Experience"; Education -> "Education"; Skills -> "Skills"
        Projects -> "Projects"; Achievements -> "Achievements"; Custom -> "Custom"
    }
    val headlinePlaceholder get() = when (this) {
        Summary -> "Summary"; Experience -> "Company"; Education -> "School"; Skills -> "Skill category"
        Projects -> "Project name"; Achievements -> "Achievement"; Custom -> "Title"
    }
    val subheadlinePlaceholder get() = when (this) {
        Summary -> "Subtitle (optional)"; Experience -> "Job title"; Education -> "Degree or field of study"
        Skills -> "Note (optional)"; Projects -> "Role or tech stack"; Achievements -> "Context (optional)"
        Custom -> "Subtitle (optional)"
    }
    /** Singular noun used in buttons: "Add position", "Add school"... */
    val itemNoun get() = when (this) {
        Summary -> "paragraph"; Experience -> "position"; Education -> "school"; Skills -> "skill group"
        Projects -> "project"; Achievements -> "achievement"; Custom -> "item"
    }
    /** In two-column templates these sections go in the sidebar. */
    val isSidebarKind get() = this == Skills || this == Education || this == Achievements
    val bulletsLabel get() = if (this == Skills) "Skills" else "Highlights"
    val supportsDates get() = this == Experience || this == Education || this == Projects
    val supportsLocation get() = this == Experience || this == Education

    companion object {
        fun from(raw: String) = entries.firstOrNull { it.raw == raw } ?: Custom
    }
}

@Serializable
data class Item(
    val headline: String = "",
    val subheadline: String? = null,
    val startDate: Instant? = null,
    val endDate: Instant? = null,
    val location: String? = null,
    val bullets: List<String> = emptyList(),
    /** Only for list keys in the UI. Never written to JSON. */
    @Transient val uid: String = UUID.randomUUID().toString()
)

@Serializable
data class Section(
    val kind: String,
    val title: String,
    val isVisible: Boolean = true,
    val items: List<Item> = emptyList(),
    @Transient val uid: String = UUID.randomUUID().toString()
) {
    val sectionKind get() = SectionKind.from(kind)
}

@Serializable
data class Theme(
    val template: String = "classic",
    val accentHex: String = "#4F46E5",
    val bodySize: Double = 11.0,
    val marginPt: Double = 48.0,
    val spacingScale: Double = 1.0,
    val pageFormat: String = "usLetter",
    val useGradient: Boolean = true
)

enum class BlockKind { text, image }

@Serializable
data class Block(
    val id: UUID = newId(),
    val kind: BlockKind,
    val text: String = "",
    @Serializable(with = Base64Serializer::class) val imageData: ByteArray? = null,
    @Serializable(with = FrameSerializer::class) val frame: Frame = Frame(48.0, 48.0, 300.0, 24.0),
    val z: Double = 0.0,
    val fontSize: Double = 14.0,
    val isBold: Boolean = false,
    val isItalic: Boolean = false,
    /** 0 left, 1 center, 2 right */
    val alignment: Int = 0,
    val colorHex: String = "#000000"
) {
    override fun equals(other: Any?) = other is Block && id == other.id && kind == other.kind && text == other.text &&
        frame == other.frame && z == other.z && fontSize == other.fontSize && isBold == other.isBold &&
        isItalic == other.isItalic && alignment == other.alignment && colorHex == other.colorHex &&
        (imageData contentEquals other.imageData)
    override fun hashCode() = id.hashCode()
}

@Serializable
data class Resume(
    val id: UUID = newId(),
    val title: String = "Untitled resume",
    val updatedAt: Instant = now(),
    val person: Person = Person(),
    val sections: List<Section> = emptyList(),
    val theme: Theme = Theme(),
    val layoutMode: String = "structured",
    val blocks: List<Block> = emptyList(),
    @Serializable(with = Base64Serializer::class) val photo: ByteArray? = null
) {
    val isFreeform get() = layoutMode == "freeform"
    fun touched() = copy(updatedAt = now())
}

/** A backup file: several resumes. Matches ResumeFile on iPhone. */
@Serializable
data class ResumeFile(
    val schemaVersion: Int = CURRENT_VERSION,
    val exportedAt: Instant? = now(),
    val app: String? = "ResumeBuilder",
    val resumes: List<Resume>
) {
    companion object { const val CURRENT_VERSION = 1 }
}

// MARK: Cover letters, applications, career

@Serializable
data class CoverLetter(
    val id: UUID = newId(),
    val title: String = "Cover letter",
    val companyName: String = "",
    val role: String = "",
    val hiringManager: String = "",
    val jobDescription: String = "",
    val body: String = "",
    val toneRaw: String = "professional",
    val styleRaw: String = "classic",
    val accentHex: String = "#4F46E5",
    val pageFormatRaw: String = "usLetter",
    val resumeID: UUID? = null,
    val sender: Person = Person(),
    val date: Instant = now(),
    val createdAt: Instant = now(),
    val updatedAt: Instant = now()
)

@Serializable
data class InterviewRound(
    val id: UUID = newId(),
    val name: String = "Interview",
    val date: Instant? = null,
    val notes: String = ""
)

enum class ApplicationStatus(val raw: String, val label: String) {
    Wishlist("wishlist", "Wishlist"), Applied("applied", "Applied"), Interviewing("interviewing", "Interviewing"),
    Offer("offer", "Offer"), Rejected("rejected", "Rejected"), Withdrawn("withdrawn", "Withdrawn");

    companion object { fun from(raw: String) = entries.firstOrNull { it.raw == raw } ?: Wishlist }
}

@Serializable
data class JobApplication(
    val id: UUID = newId(),
    val company: String = "",
    val role: String = "",
    val statusRaw: String = "wishlist",
    val appliedDate: Instant? = null,
    val jobURL: String = "",
    val location: String = "",
    val salary: String = "",
    val notes: String = "",
    val jobDescription: String = "",
    val resumeID: UUID? = null,
    val resumeTitle: String = "",
    val rounds: List<InterviewRound> = emptyList(),
    val createdAt: Instant = now(),
    val updatedAt: Instant = now()
) {
    val status get() = ApplicationStatus.from(statusRaw)
}

@Serializable
data class CareerProfile(
    val id: UUID = newId(),
    val person: Person = Person(),
    val summary: String = "",
    val createdAt: Instant = now(),
    val updatedAt: Instant = now()
)

enum class CareerItemKind(val raw: String, val title: String, val singular: String,
                          val orgLabel: String, val titleLabel: String) {
    Job("job", "Work experience", "job", "Employer", "Job title"),
    Education("education", "Education", "school", "School", "Degree or program"),
    Certification("certification", "Certifications", "certification", "Issued by", "Name"),
    Project("project", "Projects", "project", "For (company or context)", "Project name");

    companion object { fun from(raw: String) = entries.firstOrNull { it.raw == raw } ?: Job }
}

@Serializable
data class CareerItem(
    val id: UUID = newId(),
    val kindRaw: String = "job",
    val organization: String = "",
    val title: String = "",
    val location: String = "",
    val startDate: Instant? = null,
    val endDate: Instant? = null,
    val createdAt: Instant = now(),
    val updatedAt: Instant = now()
) {
    val kind get() = CareerItemKind.from(kindRaw)
    val displayTitle: String
        get() {
            val t = title.trim(); val o = organization.trim()
            if (t.isNotEmpty() && o.isNotEmpty()) return "$t, $o"
            return if (t.isEmpty()) (if (o.isEmpty()) "Untitled ${kind.singular}" else o) else t
        }
}

@Serializable
data class Achievement(
    val id: UUID = newId(),
    val text: String = "",
    val tags: List<String> = emptyList(),
    val itemID: UUID? = null,
    /** manual, import or journal */
    val sourceRaw: String = "manual",
    val isPinned: Boolean = false,
    val createdAt: Instant = now(),
    val updatedAt: Instant = now()
)

@Serializable
data class CareerSkill(
    val id: UUID = newId(),
    val name: String = "",
    val group: String = "Skills",
    val updatedAt: Instant = now()
)
