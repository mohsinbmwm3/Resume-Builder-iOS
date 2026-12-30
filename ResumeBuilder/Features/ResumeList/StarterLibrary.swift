import Foundation

/// A fully written example resume for one kind of job. Everything in it is fictional: invented
/// people, example.com addresses and reserved 555-01xx phone numbers. Users replace it with their own.
struct ResumeStarter: Identifiable {
    let id: String
    let profession: String
    let category: String
    let symbol: String
    let blurb: String
    let template: ResumeTemplate
    let accentHex: String
    let build: () -> Resume
}

enum StarterLibrary {
    /// Shown first. Also the starter used by `SampleResume.make()`.
    static let defaultID = "software-engineer"

    static let all: [ResumeStarter] = [
        ResumeStarter(id: "software-engineer", profession: "Software engineer", category: "Technology", symbol: "chevron.left.forwardslash.chevron.right",
                      blurb: "Mobile and backend", template: .classic, accentHex: "#4F46E5", build: { SampleResume.make() }),
        ResumeStarter(id: "data-analyst", profession: "Data analyst", category: "Technology", symbol: "chart.bar.xaxis",
                      blurb: "Reporting and insight", template: .modern, accentHex: "#0E7490", build: { StarterContent.dataAnalyst() }),
        ResumeStarter(id: "registered-nurse", profession: "Registered nurse", category: "Healthcare", symbol: "cross.case.fill",
                      blurb: "Hospital and clinical", template: .modern, accentHex: "#0F766E", build: { StarterContent.nurse() }),
        ResumeStarter(id: "medical-office", profession: "Medical office administrator", category: "Healthcare", symbol: "stethoscope",
                      blurb: "Front desk and billing", template: .timeline, accentHex: "#0369A1", build: { StarterContent.medicalOffice() }),
        ResumeStarter(id: "teacher", profession: "Elementary teacher", category: "Education", symbol: "graduationcap.fill",
                      blurb: "Classroom and curriculum", template: .banner, accentHex: "#B45309", build: { StarterContent.teacher() }),
        ResumeStarter(id: "sales", profession: "Sales representative", category: "Sales and marketing", symbol: "chart.line.uptrend.xyaxis",
                      blurb: "Quota and relationships", template: .accent, accentHex: "#B91C1C", build: { StarterContent.sales() }),
        ResumeStarter(id: "marketing", profession: "Marketing manager", category: "Sales and marketing", symbol: "megaphone.fill",
                      blurb: "Campaigns and brand", template: .ribbon, accentHex: "#7C3AED", build: { StarterContent.marketing() }),
        ResumeStarter(id: "customer-support", profession: "Customer support specialist", category: "Service", symbol: "headset",
                      blurb: "Calls, chat and email", template: .spotlight, accentHex: "#0891B2", build: { StarterContent.support() }),
        ResumeStarter(id: "accountant", profession: "Accountant", category: "Finance and legal", symbol: "percent",
                      blurb: "Close, tax and audit", template: .executive, accentHex: "#1E3A8A", build: { StarterContent.accountant() }),
        ResumeStarter(id: "paralegal", profession: "Paralegal", category: "Finance and legal", symbol: "scroll.fill",
                      blurb: "Litigation support", template: .executive, accentHex: "#334155", build: { StarterContent.paralegal() }),
        ResumeStarter(id: "admin-assistant", profession: "Administrative assistant", category: "Office", symbol: "calendar.badge.clock",
                      blurb: "Schedules and operations", template: .concise, accentHex: "#4F46E5", build: { StarterContent.adminAssistant() }),
        ResumeStarter(id: "hr", profession: "HR generalist", category: "Office", symbol: "person.2.fill",
                      blurb: "Hiring and people ops", template: .profile, accentHex: "#BE185D", build: { StarterContent.hr() }),
        ResumeStarter(id: "project-manager", profession: "Project manager", category: "Operations", symbol: "list.bullet.clipboard.fill",
                      blurb: "Delivery and budgets", template: .timeline, accentHex: "#1D4ED8", build: { StarterContent.projectManager() }),
        ResumeStarter(id: "logistics", profession: "Logistics coordinator", category: "Operations", symbol: "shippingbox.fill",
                      blurb: "Warehouse and freight", template: .concise, accentHex: "#15803D", build: { StarterContent.logistics() }),
        ResumeStarter(id: "retail-manager", profession: "Retail store manager", category: "Service", symbol: "bag.fill",
                      blurb: "Team and store results", template: .sidebar, accentHex: "#C2410C", build: { StarterContent.retailManager() }),
        ResumeStarter(id: "chef", profession: "Sous chef", category: "Hospitality", symbol: "fork.knife",
                      blurb: "Kitchen and menu", template: .elegant, accentHex: "#78350F", build: { StarterContent.chef() }),
        ResumeStarter(id: "electrician", profession: "Electrician", category: "Skilled trades", symbol: "bolt.fill",
                      blurb: "Licensed, residential and commercial", template: .plain, accentHex: "#CA8A04", build: { StarterContent.electrician() }),
        ResumeStarter(id: "graphic-designer", profession: "Graphic designer", category: "Creative", symbol: "paintbrush.pointed.fill",
                      blurb: "Brand and print", template: .profile, accentHex: "#DB2777", build: { StarterContent.designer() }),
        ResumeStarter(id: "mechanical-engineer", profession: "Mechanical engineer", category: "Engineering", symbol: "gearshape.2.fill",
                      blurb: "Design and testing", template: .classic, accentHex: "#374151", build: { StarterContent.mechanicalEngineer() }),
        ResumeStarter(id: "recent-graduate", profession: "Recent graduate", category: "Entry level", symbol: "sparkles",
                      blurb: "First job, internships", template: .spotlight, accentHex: "#16A34A", build: { StarterContent.graduate() })
    ]

    static func starter(id: String) -> ResumeStarter? { all.first { $0.id == id } }

    /// Starters grouped for the picker, in the order the categories first appear.
    static var categories: [String] {
        var seen: [String] = []
        for s in all where !seen.contains(s.category) { seen.append(s.category) }
        return seen
    }
}

// MARK: - Building blocks

struct YearMonth {
    let year: Int
    let month: Int
    init(_ year: Int, _ month: Int) { self.year = year; self.month = month }

    var date: Date {
        Calendar(identifier: .gregorian).date(from: DateComponents(year: year, month: month, day: 1))
            ?? Date(timeIntervalSince1970: 0)
    }
}

struct StarterJob {
    let org: String
    let role: String
    let place: String
    let from: YearMonth
    /// Nil means the job is current and reads as "Present".
    let to: YearMonth?
    let bullets: [String]
}

struct StarterSchool {
    let name: String
    let degree: String
    let place: String
    let from: Int
    let to: Int
}

struct StarterExtra {
    let kind: SectionKind
    let title: String
    let items: [(headline: String, detail: String?)]
}

enum StarterBuilder {
    static func make(title: String, name: String, headline: String, email: String, phone: String, location: String,
                     links: [(String, String)] = [], summary: String, skills: [(String, [String])],
                     jobs: [StarterJob], schools: [StarterSchool], extras: [StarterExtra] = [],
                     template: ResumeTemplate, accentHex: String) -> Resume {
        var sections: [SectionModel] = []
        sections.append(SectionModel(kind: .summary, title: "Summary", items: [ItemModel(headline: summary)]))

        let skillItems = skills.map { ItemModel(headline: $0.0, bullets: $0.1) }
        sections.append(SectionModel(kind: .skills, title: "Skills", items: skillItems))

        let jobItems = jobs.map { job in
            ItemModel(headline: job.org, subheadline: job.role, startDate: job.from.date, endDate: job.to?.date,
                      bullets: job.bullets, location: job.place)
        }
        sections.append(SectionModel(kind: .experience, title: "Experience", items: jobItems))

        let schoolItems = schools.map { s in
            ItemModel(headline: s.name, subheadline: s.degree, startDate: YearMonth(s.from, 8).date,
                      endDate: YearMonth(s.to, 5).date, location: s.place)
        }
        sections.append(SectionModel(kind: .education, title: "Education", items: schoolItems))

        for extra in extras {
            let items = extra.items.map { ItemModel(headline: $0.headline, subheadline: $0.detail) }
            sections.append(SectionModel(kind: extra.kind, title: extra.title, items: items))
        }

        let person = Person(fullName: name, headline: headline, email: email, phone: phone, location: location,
                            links: links.map { LinkItem(label: $0.0, url: $0.1) })

        let theme = ThemeModel.default
        theme.templateRaw = template.rawValue
        theme.accentHex = accentHex

        let resume = Resume(title: title, person: person, sections: sections, theme: theme, layoutMode: .structured)
        resume.photoData = PhotoImport.placeholderPortrait()
        resume.renumber()
        return resume
    }
}
