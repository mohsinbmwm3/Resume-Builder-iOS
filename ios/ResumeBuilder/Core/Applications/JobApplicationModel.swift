import Foundation
import SwiftData
import SwiftUI

enum ApplicationStatus: String, CaseIterable, Identifiable, Codable {
    case wishlist, applied, interviewing, offer, rejected, withdrawn

    var id: String { rawValue }

    var title: String {
        switch self {
        case .wishlist: return "Wishlist"
        case .applied: return "Applied"
        case .interviewing: return "Interviewing"
        case .offer: return "Offer"
        case .rejected: return "Rejected"
        case .withdrawn: return "Withdrawn"
        }
    }

    var symbol: String {
        switch self {
        case .wishlist: return "star"
        case .applied: return "paperplane"
        case .interviewing: return "person.2"
        case .offer: return "checkmark.seal"
        case .rejected: return "xmark.circle"
        case .withdrawn: return "arrow.uturn.backward.circle"
        }
    }

    var color: Color {
        switch self {
        case .wishlist: return .gray
        case .applied: return .blue
        case .interviewing: return .orange
        case .offer: return .green
        case .rejected: return .red
        case .withdrawn: return .secondary
        }
    }
}

struct InterviewRound: Codable, Hashable, Identifiable {
    var id = UUID()
    var name: String = "Interview"
    var date: Date? = nil
    var notes: String = ""
}

/// One job you're pursuing. Everything stays on the device.
@Model
final class JobApplication: Identifiable {
    @Attribute(.unique) var id: UUID
    var company: String
    var role: String
    var statusRaw: String
    var appliedDate: Date?
    var jobURL: String
    var location: String
    var salary: String
    var notes: String
    var jobDescription: String
    /// Which resume was sent. The title is kept too, so it still reads right if the resume is renamed or deleted.
    var resumeID: UUID?
    var resumeTitle: String
    var rounds: [InterviewRound]
    var createdAt: Date
    var updatedAt: Date

    init(id: UUID = UUID(), company: String = "", role: String = "", status: ApplicationStatus = .wishlist) {
        self.id = id
        self.company = company
        self.role = role
        self.statusRaw = status.rawValue
        self.appliedDate = nil
        self.jobURL = ""
        self.location = ""
        self.salary = ""
        self.notes = ""
        self.jobDescription = ""
        self.resumeID = nil
        self.resumeTitle = ""
        self.rounds = []
        self.createdAt = Date()
        self.updatedAt = Date()
    }

    var status: ApplicationStatus {
        get { ApplicationStatus(rawValue: statusRaw) ?? .wishlist }
        set {
            statusRaw = newValue.rawValue
            // Moving to Applied records today's date if none was set.
            if newValue == .applied, appliedDate == nil { appliedDate = Date() }
        }
    }

    func touch() { updatedAt = Date() }

    var displayCompany: String {
        let t = company.trimmingCharacters(in: .whitespacesAndNewlines)
        return t.isEmpty ? "New application" : t
    }

    /// The next interview that hasn't happened yet.
    var nextInterview: InterviewRound? {
        rounds.filter { ($0.date ?? .distantPast) > Date() }.min { ($0.date ?? .distantFuture) < ($1.date ?? .distantFuture) }
    }
}
