package com.resumebuilder.app.starters

import com.resumebuilder.app.data.Item
import com.resumebuilder.app.data.LinkItem
import com.resumebuilder.app.data.Person
import com.resumebuilder.app.data.Resume
import com.resumebuilder.app.data.Section
import com.resumebuilder.app.data.SectionKind
import com.resumebuilder.app.data.Theme
import com.resumebuilder.app.render.PhotoImport
import com.resumebuilder.app.render.ResumeTemplate
import java.time.LocalDate
import java.time.ZoneOffset

/**
 * A fully written example resume for one kind of job. Everything in it is fictional: invented people,
 * example.com addresses and reserved 555-01xx phone numbers. Users replace it with their own.
 */
class ResumeStarter(
    val id: String,
    val profession: String,
    val category: String,
    val symbol: String,
    val blurb: String,
    val template: ResumeTemplate,
    val accentHex: String,
    val build: () -> Resume
)

object StarterLibrary {
    /** Shown first. Also the starter used by [SampleResume.make]. */
    const val defaultId = "software-engineer"

    val all: List<ResumeStarter> = listOf(
        ResumeStarter("software-engineer", "Software engineer", "Technology", "code", "Mobile and backend", ResumeTemplate.Classic, "#4F46E5") { SampleResume.make() },
        ResumeStarter("data-analyst", "Data analyst", "Technology", "chart", "Reporting and insight", ResumeTemplate.Modern, "#0E7490") { StarterContent.dataAnalyst() },
        ResumeStarter("registered-nurse", "Registered nurse", "Healthcare", "health", "Hospital and clinical", ResumeTemplate.Modern, "#0F766E") { StarterContent.nurse() },
        ResumeStarter("medical-office", "Medical office administrator", "Healthcare", "medical", "Front desk and billing", ResumeTemplate.Timeline, "#0369A1") { StarterContent.medicalOffice() },
        ResumeStarter("teacher", "Elementary teacher", "Education", "school", "Classroom and curriculum", ResumeTemplate.Banner, "#B45309") { StarterContent.teacher() },
        ResumeStarter("sales", "Sales representative", "Sales and marketing", "trend", "Quota and relationships", ResumeTemplate.Accent, "#B91C1C") { StarterContent.sales() },
        ResumeStarter("marketing", "Marketing manager", "Sales and marketing", "campaign", "Campaigns and brand", ResumeTemplate.Ribbon, "#7C3AED") { StarterContent.marketing() },
        ResumeStarter("customer-support", "Customer support specialist", "Service", "support", "Calls, chat and email", ResumeTemplate.Spotlight, "#0891B2") { StarterContent.support() },
        ResumeStarter("accountant", "Accountant", "Finance and legal", "percent", "Close, tax and audit", ResumeTemplate.Executive, "#1E3A8A") { StarterContent.accountant() },
        ResumeStarter("paralegal", "Paralegal", "Finance and legal", "legal", "Litigation support", ResumeTemplate.Executive, "#334155") { StarterContent.paralegal() },
        ResumeStarter("admin-assistant", "Administrative assistant", "Office", "calendar", "Schedules and operations", ResumeTemplate.Concise, "#4F46E5") { StarterContent.adminAssistant() },
        ResumeStarter("hr", "HR generalist", "Office", "people", "Hiring and people ops", ResumeTemplate.Profile, "#BE185D") { StarterContent.hr() },
        ResumeStarter("project-manager", "Project manager", "Operations", "checklist", "Delivery and budgets", ResumeTemplate.Timeline, "#1D4ED8") { StarterContent.projectManager() },
        ResumeStarter("logistics", "Logistics coordinator", "Operations", "box", "Warehouse and freight", ResumeTemplate.Concise, "#15803D") { StarterContent.logistics() },
        ResumeStarter("retail-manager", "Retail store manager", "Service", "bag", "Team and store results", ResumeTemplate.Sidebar, "#C2410C") { StarterContent.retailManager() },
        ResumeStarter("chef", "Sous chef", "Hospitality", "food", "Kitchen and menu", ResumeTemplate.Elegant, "#78350F") { StarterContent.chef() },
        ResumeStarter("electrician", "Electrician", "Skilled trades", "bolt", "Licensed, residential and commercial", ResumeTemplate.Plain, "#CA8A04") { StarterContent.electrician() },
        ResumeStarter("graphic-designer", "Graphic designer", "Creative", "brush", "Brand and print", ResumeTemplate.Profile, "#DB2777") { StarterContent.designer() },
        ResumeStarter("mechanical-engineer", "Mechanical engineer", "Engineering", "gear", "Design and testing", ResumeTemplate.Classic, "#374151") { StarterContent.mechanicalEngineer() },
        ResumeStarter("recent-graduate", "Recent graduate", "Entry level", "sparkle", "First job, internships", ResumeTemplate.Spotlight, "#16A34A") { StarterContent.graduate() }
    )

    fun starter(id: String) = all.firstOrNull { it.id == id }

    /** Starters grouped for the picker, in the order the categories first appear. */
    val categories: List<String> get() = all.map { it.category }.distinct()
}

// MARK: Building blocks

class YearMonth(val year: Int, val month: Int) {
    val date get() = LocalDate.of(year, month, 1).atStartOfDay().toInstant(ZoneOffset.UTC)
}

class StarterJob(val org: String, val role: String, val place: String, val from: YearMonth,
                 /** Null means the job is current and reads as "Present". */
                 val to: YearMonth?, val bullets: List<String>)

class StarterSchool(val name: String, val degree: String, val place: String, val from: Int, val to: Int)

class StarterExtra(val kind: SectionKind, val title: String, val items: List<Pair<String, String?>>)

object StarterBuilder {
    fun make(
        title: String, name: String, headline: String, email: String, phone: String, location: String,
        links: List<Pair<String, String>> = emptyList(), summary: String, skills: List<Pair<String, List<String>>>,
        jobs: List<StarterJob>, schools: List<StarterSchool>, extras: List<StarterExtra> = emptyList(),
        template: ResumeTemplate, accentHex: String
    ): Resume {
        val sections = mutableListOf<Section>()
        sections += Section("summary", "Summary", items = listOf(Item(headline = summary)))
        sections += Section("skills", "Skills", items = skills.map { Item(headline = it.first, bullets = it.second) })
        sections += Section("experience", "Experience", items = jobs.map { j ->
            Item(j.org, j.role, j.from.date, j.to?.date, j.place, j.bullets)
        })
        sections += Section("education", "Education", items = schools.map { s ->
            Item(s.name, s.degree, YearMonth(s.from, 8).date, YearMonth(s.to, 5).date, s.place)
        })
        for (e in extras) {
            sections += Section(e.kind.raw, e.title, items = e.items.map { Item(headline = it.first, subheadline = it.second) })
        }
        return Resume(
            title = title,
            person = Person(name, headline, email, phone, location, links.map { LinkItem(label = it.first, url = it.second) }),
            sections = sections,
            theme = Theme(template = template.raw, accentHex = accentHex),
            photo = PhotoImport.placeholderPortrait()
        )
    }
}

/** Builds ready-to-insert resumes. */
object SampleResume {
    private fun d(y: Int, m: Int) = YearMonth(y, m).date

    fun make(): Resume {
        val summary = Item(headline = "Lead Mobile Engineer with 9+ years architecting secure, high-performance apps across productivity, fintech, and health. Ships user-facing features end to end, partners tightly with product, and keeps quality and observability top of mind. Comfortable leading teams through ambiguous roadmaps and mentoring engineers across platforms.")
        val mobile = Item(headline = "Mobile development", bullets = listOf(
            "iOS: Swift, SwiftUI, Objective-C, Combine, Core Data, SiriKit, AVFoundation, MapKit, Core ML",
            "Flutter: Dart, Bloc, Provider, Cupertino and Material libraries",
            "Android: Kotlin, Jetpack, Compose, Retrofit",
            "Architecture: MVVM, Clean Architecture, modularization"))
        val backend = Item(headline = "Backend and microservices", bullets = listOf("Spring Boot, Spring Batch, RESTful APIs, GraphQL, Docker, Java"))
        val cicd = Item(headline = "CI/CD and observability", bullets = listOf(
            "Jenkins, GitHub Actions, Fastlane, Docker, XCTest, Appium, Firebase",
            "Certified ScrumMaster (CSM) • AWS Solutions Architect training"))
        val security = Item(headline = "Security and compliance", bullets = listOf("GDPR, OAuth2, PCI-DSS, SOC2"))
        val experience = Item("Nova Apps", "Lead iOS engineer", d(2022, 1), null, "Austin, TX", listOf(
            "Lead a multi-platform squad delivering quarterly releases of the Nova productivity suite, improving mobile MAU by 18% and sustaining 99% crash-free sessions.",
            "Own full-stack delivery across SwiftUI, Kotlin, and Spring Boot services, coordinating requirements with design, QA, and platform guilds.",
            "Designed secure sync APIs for file collaboration and permissions, partnering with infra teams to roll out zero-downtime migrations.",
            "Built an offline-first sync engine (Core Data + background tasks) that reduced failed writes in low-connectivity regions by 40%.",
            "Piloted on-device ML document tagging, compressing the model to under 40 MB while keeping inference latency below 50 ms."))
        val earlier = Item("Pixel Harbor Studios", "iOS engineer", d(2014, 4), d(2022, 1), "Austin, TX", listOf(
            "Shipped 14 releases of a consumer photo app with more than 2 million downloads and a 4.7 App Store rating.",
            "Moved the codebase from Objective-C to Swift module by module, cutting build times by 35%.",
            "Mentored 6 junior engineers and ran the team's code review practice."))
        val education = Item("State University", "B.S., Computer Science", d(2010, 8), d(2014, 5), "Austin, TX")
        return Resume(
            title = "Software engineer sample",
            person = Person("Jordan Rivera", "Lead Mobile Engineer", "jordan.rivera@example.com", "+1 (512) 555-0109", "Austin, TX",
                listOf(LinkItem(label = "Portfolio", url = "https://portfolio.example.com"),
                    LinkItem(label = "GitHub", url = "https://github.example.com/jordan-rivera"))),
            sections = listOf(
                Section("summary", "Summary", items = listOf(summary)),
                Section("skills", "Skills", items = listOf(mobile, backend, cicd, security)),
                Section("experience", "Experience", items = listOf(experience, earlier)),
                Section("education", "Education", items = listOf(education))
            ),
            photo = PhotoImport.placeholderPortrait()
        )
    }

    /** A new, empty resume. */
    fun blank(): Resume = Resume(
        title = "Untitled resume",
        sections = listOf(
            Section("summary", "Summary", items = listOf(Item(headline = ""))),
            Section("experience", "Experience"),
            Section("education", "Education"),
            Section("skills", "Skills")
        )
    )
}
