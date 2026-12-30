import Foundation
import SwiftData

/// The kinds of things a career profile keeps besides skills and achievements.
enum CareerItemKind: String, Codable, CaseIterable, Identifiable {
    case job, education, certification, project

    var id: String { rawValue }

    var sectionTitle: String {
        switch self {
        case .job: return "Work experience"
        case .education: return "Education"
        case .certification: return "Certifications"
        case .project: return "Projects"
        }
    }

    var singular: String {
        switch self {
        case .job: return "job"
        case .education: return "school"
        case .certification: return "certification"
        case .project: return "project"
        }
    }

    var symbol: String {
        switch self {
        case .job: return "briefcase"
        case .education: return "graduationcap"
        case .certification: return "checkmark.seal"
        case .project: return "hammer"
        }
    }

    var organizationLabel: String {
        switch self {
        case .job: return "Employer"
        case .education: return "School"
        case .certification: return "Issued by"
        case .project: return "For (company or context)"
        }
    }

    var titleLabel: String {
        switch self {
        case .job: return "Job title"
        case .education: return "Degree or program"
        case .certification: return "Name"
        case .project: return "Project name"
        }
    }

    var supportsDates: Bool { true }
    /// Achievements (bullet points) can be attached to these.
    var supportsAchievements: Bool { self == .job || self == .project }
}

/// You, once. Every resume is generated from this instead of being typed again.
@Model
final class CareerProfile {
    @Attribute(.unique) var id: UUID
    var person: Person
    var summary: String
    var createdAt: Date
    var updatedAt: Date

    init(id: UUID = UUID(), person: Person = Person(), summary: String = "") {
        self.id = id
        self.person = person
        self.summary = summary
        self.createdAt = Date()
        self.updatedAt = Date()
    }
}

/// A job, school, certification or project in your history.
@Model
final class CareerItem {
    @Attribute(.unique) var id: UUID
    var kindRaw: String
    var organization: String
    var title: String
    var location: String
    var startDate: Date?
    var endDate: Date?
    var createdAt: Date
    var updatedAt: Date

    init(id: UUID = UUID(), kind: CareerItemKind, organization: String = "", title: String = "",
         location: String = "", startDate: Date? = nil, endDate: Date? = nil) {
        self.id = id
        self.kindRaw = kind.rawValue
        self.organization = organization
        self.title = title
        self.location = location
        self.startDate = startDate
        self.endDate = endDate
        self.createdAt = Date()
        self.updatedAt = Date()
    }

    var kind: CareerItemKind {
        get { CareerItemKind(rawValue: kindRaw) ?? .job }
        set { kindRaw = newValue.rawValue }
    }

    var displayTitle: String {
        let t = title.trimmingCharacters(in: .whitespacesAndNewlines)
        let o = organization.trimmingCharacters(in: .whitespacesAndNewlines)
        if !t.isEmpty && !o.isEmpty { return "\(t), \(o)" }
        return t.isEmpty ? (o.isEmpty ? "Untitled \(kind.singular)" : o) : t
    }
}

/// One thing you did, written as a resume bullet. The unit that gets picked for each job application.
@Model
final class Achievement {
    enum Source: String { case manual, imported = "import", journal }

    @Attribute(.unique) var id: UUID
    var text: String
    var tags: [String]
    /// The job or project it belongs to. Nil for a general achievement.
    var itemID: UUID?
    var sourceRaw: String
    var isPinned: Bool
    var createdAt: Date
    var updatedAt: Date

    init(id: UUID = UUID(), text: String, tags: [String] = [], itemID: UUID? = nil,
         source: Source = .manual, isPinned: Bool = false, createdAt: Date = Date()) {
        self.id = id
        self.text = text
        self.tags = tags
        self.itemID = itemID
        self.sourceRaw = source.rawValue
        self.isPinned = isPinned
        self.createdAt = createdAt
        self.updatedAt = Date()
    }

    var source: Source { Source(rawValue: sourceRaw) ?? .manual }
}

/// A single skill, with the group it is shown under.
@Model
final class CareerSkill {
    @Attribute(.unique) var id: UUID
    var name: String
    var group: String
    var updatedAt: Date

    init(id: UUID = UUID(), name: String, group: String = "Skills") {
        self.id = id
        self.name = name
        self.group = group
        self.updatedAt = Date()
    }
}

/// The profile is a single record. This finds it, or makes an empty one the first time.
enum CareerStore {
    @MainActor
    static func profile(in context: ModelContext) -> CareerProfile {
        if let existing = (try? context.fetch(FetchDescriptor<CareerProfile>()))?.first { return existing }
        let created = CareerProfile()
        context.insert(created)
        try? context.save()
        return created
    }
}
