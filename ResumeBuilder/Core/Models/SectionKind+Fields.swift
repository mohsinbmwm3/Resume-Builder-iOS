import Foundation

/// Per-kind editor behavior, so each section type asks for the right fields.
extension SectionKind {
    var defaultTitle: String {
        switch self {
        case .summary: return "Summary"
        case .experience: return "Experience"
        case .education: return "Education"
        case .skills: return "Skills"
        case .projects: return "Projects"
        case .achievements: return "Achievements"
        case .custom: return "Custom"
        }
    }

    var headlinePlaceholder: String {
        switch self {
        case .summary: return "Summary"
        case .experience: return "Company"
        case .education: return "School"
        case .skills: return "Skill category"
        case .projects: return "Project name"
        case .achievements: return "Achievement"
        case .custom: return "Title"
        }
    }

    var subheadlinePlaceholder: String {
        switch self {
        case .summary: return "Subtitle (optional)"
        case .experience: return "Job title"
        case .education: return "Degree or field of study"
        case .skills: return "Note (optional)"
        case .projects: return "Role or tech stack"
        case .achievements: return "Context (optional)"
        case .custom: return "Subtitle (optional)"
        }
    }

    var symbolName: String {
        switch self {
        case .summary: return "text.alignleft"
        case .experience: return "briefcase"
        case .education: return "graduationcap"
        case .skills: return "wrench.and.screwdriver"
        case .projects: return "folder"
        case .achievements: return "rosette"
        case .custom: return "square.and.pencil"
        }
    }

    /// Singular noun used in buttons: "Add position", "Add school"…
    var itemNoun: String {
        switch self {
        case .summary: return "paragraph"
        case .experience: return "position"
        case .education: return "school"
        case .skills: return "skill group"
        case .projects: return "project"
        case .achievements: return "achievement"
        case .custom: return "item"
        }
    }

    /// In two-column templates these sections go in the sidebar.
    var isSidebarKind: Bool {
        switch self {
        case .skills, .education, .achievements: return true
        default: return false
        }
    }

    var bulletsLabel: String {
        self == .skills ? "Skills" : "Highlights"
    }

    var supportsDates: Bool {
        switch self {
        case .experience, .education, .projects: return true
        default: return false
        }
    }

    var supportsLocation: Bool {
        switch self {
        case .experience, .education: return true
        default: return false
        }
    }
}
